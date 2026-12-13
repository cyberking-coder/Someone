-- =============================================================================
-- Phase 0 POC — server-authoritative session timer, deadline and durable termination
-- (PRD §13.4–13.5 as amended by Founder Decisions D-002 and D-016, approved 2026-12-13).
-- Feasibility probe only; Phase 1/3 migrations supersede it. v1 is in git history.
--
-- Accrual: delivered seconds accrue only inside a "segment", which is open iff
--   both participants are connected AND the recording is ready (EGRESS_ACTIVE).
--   States while live:
--     ACTIVE            segment open;   deadline_at = segment start + remaining
--     RECONNECTING      a participant is gone; grace_deadline_at (60 s window, 120 s total)
--     RECORDING_PAUSED  both present but recording not ready (D-016); peers cannot hear
--                       each other (media gate); recording_recovery_deadline_at = +15 s;
--                       one recovery attempt per session, a second interruption ends it.
-- Termination (D-002): request_termination() closes any open segment AT REQUEST TIME,
--   sets ENDING, and inserts a durable termination job in the SAME transaction.
--   No transaction is ever held open across a network call: the enforcer claims a job
--   (lease), calls the provider (DeleteRoom) outside any transaction, then confirms or
--   reports failure (exponential backoff, never abandoned; escalated after N attempts).
-- Every state change increments state_version. All times come from the DB clock.
-- =============================================================================

create schema if not exists poc;

-- POC only: reset v1 objects so this file can be re-applied.
drop function if exists poc.sweep_due_sessions() cascade;
drop table if exists poc.termination_jobs cascade;
drop table if exists poc.recording_coverage_gaps cascade;
drop table if exists poc.incidents cascade;
drop table if exists poc.session_events cascade;
drop table if exists poc.session_segments cascade;
drop table if exists poc.sessions cascade;
drop type if exists poc.session_state cascade;
do $$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'poc' and p.proname in ('on_connected','on_disconnected','claim_due_sessions','complete_session',
              'on_recording_ready','on_recording_interrupted','request_termination','claim_termination_jobs',
              'confirm_termination','fail_termination','reconcile_terminations','recompute_session','session_due_at')
  loop execute 'drop function ' || f || ' cascade'; end loop;
end $$;

create type poc.session_state as enum (
  'CREATED','CONSENT_PENDING','READY','CONNECTING','ACTIVE','RECONNECTING','RECORDING_PAUSED',
  'ENDING','COMPLETED','FAILED','CANCELLED','EXPIRED');

create table poc.sessions (
  id                             uuid primary key default gen_random_uuid(),
  state                          poc.session_state not null default 'CREATED',
  state_version                  bigint not null default 1,
  allowed_seconds                integer not null check (allowed_seconds > 0 and allowed_seconds <= 3600),
  delivered_seconds              integer not null default 0 check (delivered_seconds >= 0),
  total_reconnect_seconds        integer not null default 0 check (total_reconnect_seconds >= 0),
  -- presence and recording readiness, maintained from provider webhooks
  participants_present           smallint not null default 0 check (participants_present between 0 and 2),
  recording_ready                boolean not null default false,
  recording_interruptions        smallint not null default 0 check (recording_interruptions >= 0),
  segment_started_at             timestamptz,
  disconnected_at                timestamptz,
  recording_paused_at            timestamptz,
  deadline_at                    timestamptz,
  grace_deadline_at              timestamptz,
  recording_recovery_deadline_at timestamptz,
  started_at                     timestamptz,
  ended_at                       timestamptz,
  termination_reason             text,
  termination_requested_at       timestamptz,
  termination_confirmed_at       timestamptz,
  termination_attempt_count      integer not null default 0 check (termination_attempt_count >= 0),
  -- D-016: never claim full coverage for a partially recorded conversation
  recording_coverage             text not null default 'NONE' check (recording_coverage in ('NONE','FULL','PARTIAL')),
  check (delivered_seconds <= allowed_seconds),
  check (total_reconnect_seconds <= 120),
  check (termination_confirmed_at is null or termination_requested_at is not null)
);

create table poc.session_segments (
  id                uuid primary key default gen_random_uuid(),
  session_id        uuid not null references poc.sessions(id),
  connected_at      timestamptz not null,
  disconnected_at   timestamptz,
  delivered_seconds integer check (delivered_seconds >= 0)
);
create unique index session_one_open_segment on poc.session_segments(session_id) where disconnected_at is null;

create table poc.session_events (
  id                uuid primary key default gen_random_uuid(),
  session_id        uuid not null references poc.sessions(id),
  provider_event_id text not null unique,     -- dedupe duplicate webhooks
  event_type        text not null,
  occurred_at       timestamptz not null,     -- provider timestamp, audit only
  received_at       timestamptz not null default now()
);

-- D-016: every interval in which the conversation was live but not being recorded.
create table poc.recording_coverage_gaps (
  id          uuid primary key default gen_random_uuid(),
  session_id  uuid not null references poc.sessions(id),
  started_at  timestamptz not null,
  ended_at    timestamptz,
  resolution  text check (resolution in ('RECOVERED','SESSION_ENDED')),
  check (ended_at is null or ended_at >= started_at)
);
create unique index recording_gap_one_open on poc.recording_coverage_gaps(session_id) where ended_at is null;

create table poc.incidents (
  id          uuid primary key default gen_random_uuid(),
  kind        text not null,      -- RECORDING_INTERRUPTED | TERMINATION_ESCALATED | ...
  session_id  uuid,
  detail      jsonb not null default '{}',
  created_at  timestamptz not null default now()
);

create table poc.termination_jobs (
  id                uuid primary key default gen_random_uuid(),
  session_id        uuid not null unique references poc.sessions(id),
  reason            text not null,
  status            text not null default 'PENDING' check (status in ('PENDING','IN_PROGRESS','CONFIRMED')),
  attempts          integer not null default 0,
  next_attempt_at   timestamptz not null default now(),
  lease_holder      text,
  lease_token       uuid,
  lease_expires_at  timestamptz,
  escalated_at      timestamptz,                -- incident raised after repeated failures
  last_error        text,
  created_at        timestamptz not null default now(),
  confirmed_at      timestamptz
);
create index termination_jobs_due on poc.termination_jobs(next_attempt_at) where status <> 'CONFIRMED';

create index sessions_due_idx on poc.sessions
  (least(deadline_at, grace_deadline_at, recording_recovery_deadline_at))
  where state in ('ACTIVE','RECONNECTING','RECORDING_PAUSED');

create or replace function poc.reconnect_window() returns integer language sql immutable as 'select 60';
create or replace function poc.reconnect_total_grace() returns integer language sql immutable as 'select 120';
create or replace function poc.recording_recovery_seconds() returns integer language sql immutable as 'select 15';
create or replace function poc.termination_escalate_after() returns integer language sql immutable as 'select 5';

-- ---------------------------------------------------------------------------
-- Core: given presence + recording flags, open/close the segment and set deadlines.
-- Caller holds the row lock. Returns the updated row.
-- ---------------------------------------------------------------------------
create or replace function poc.recompute_session(p_session uuid) returns poc.sessions
language plpgsql as $$
declare s poc.sessions; v_now timestamptz := now(); v_secs int; v_grace int; v_state poc.session_state;
begin
  select * into s from poc.sessions where id = p_session;
  if s.state not in ('READY','CONNECTING','ACTIVE','RECONNECTING','RECORDING_PAUSED') then return s; end if;

  -- 1. Close an open segment if the accrual condition no longer holds.
  if s.segment_started_at is not null and not (s.participants_present = 2 and s.recording_ready) then
    v_secs := least(s.allowed_seconds - s.delivered_seconds, floor(extract(epoch from v_now - s.segment_started_at))::int);
    update poc.session_segments set disconnected_at = v_now, delivered_seconds = v_secs
     where session_id = p_session and disconnected_at is null;
    s.delivered_seconds := s.delivered_seconds + v_secs;
    s.segment_started_at := null;
  end if;

  -- 2. Reconnect accounting: a participant returned.
  if s.disconnected_at is not null and s.participants_present = 2 then
    s.total_reconnect_seconds := least(poc.reconnect_total_grace(),
      s.total_reconnect_seconds + ceil(extract(epoch from v_now - s.disconnected_at))::int);
    s.disconnected_at := null;
  end if;
  -- Recording recovered.
  if s.recording_paused_at is not null and s.recording_ready then
    s.recording_paused_at := null;
  end if;

  -- 3. Decide the state and deadlines.
  if s.participants_present = 2 and s.recording_ready then
    v_state := 'ACTIVE';
    if s.segment_started_at is null then
      insert into poc.session_segments(session_id, connected_at) values (p_session, v_now);
      s.segment_started_at := v_now;
      s.started_at := coalesce(s.started_at, v_now);
    end if;
    s.deadline_at := s.segment_started_at + make_interval(secs => s.allowed_seconds - s.delivered_seconds);
    s.grace_deadline_at := null;
    s.recording_recovery_deadline_at := null;
  else
    s.deadline_at := null;
    if s.participants_present < 2 and s.started_at is not null then
      v_state := 'RECONNECTING';
      if s.disconnected_at is null then s.disconnected_at := v_now; end if;
      v_grace := least(poc.reconnect_window(), poc.reconnect_total_grace() - s.total_reconnect_seconds);
      s.grace_deadline_at := s.disconnected_at + make_interval(secs => greatest(v_grace, 0));
    elsif s.participants_present = 2 and not s.recording_ready and s.started_at is not null then
      v_state := 'RECORDING_PAUSED';
      s.grace_deadline_at := null;
    else
      v_state := case when s.participants_present = 0 and s.state = 'READY' then 'READY' else 'CONNECTING' end;
      s.grace_deadline_at := null;
    end if;
    if s.recording_paused_at is not null then
      s.recording_recovery_deadline_at := s.recording_paused_at + make_interval(secs => poc.recording_recovery_seconds());
    else
      s.recording_recovery_deadline_at := null;
    end if;
  end if;

  update poc.sessions set
    state = v_state,
    state_version = state_version + case when (state, deadline_at, grace_deadline_at, recording_recovery_deadline_at, delivered_seconds)
                                         is distinct from (v_state, s.deadline_at, s.grace_deadline_at, s.recording_recovery_deadline_at, s.delivered_seconds)
                                    then 1 else 0 end,
    delivered_seconds = s.delivered_seconds,
    total_reconnect_seconds = s.total_reconnect_seconds,
    segment_started_at = s.segment_started_at,
    disconnected_at = s.disconnected_at,
    recording_paused_at = s.recording_paused_at,
    deadline_at = s.deadline_at,
    grace_deadline_at = s.grace_deadline_at,
    recording_recovery_deadline_at = s.recording_recovery_deadline_at,
    started_at = s.started_at
  where id = p_session returning * into s;
  return s;
end $$;

-- Dedupe a provider event; returns false if already seen.
create or replace function poc.record_event(p_session uuid, p_event_id text, p_type text, p_occurred timestamptz)
returns boolean language plpgsql as $$
begin
  insert into poc.session_events(session_id, provider_event_id, event_type, occurred_at)
  values (p_session, p_event_id, p_type, p_occurred) on conflict (provider_event_id) do nothing;
  return found;
end $$;

-- ---------------------------------------------------------------------------
-- Webhook handlers (idempotent on provider_event_id).
-- ---------------------------------------------------------------------------
create or replace function poc.on_connected(p_session uuid, p_event_id text, p_occurred timestamptz)
returns poc.sessions language plpgsql as $$
declare s poc.sessions;
begin
  select * into s from poc.sessions where id = p_session for update;
  if not poc.record_event(p_session, p_event_id, 'participant_joined', p_occurred) then return s; end if;
  if s.state not in ('READY','CONNECTING','ACTIVE','RECONNECTING','RECORDING_PAUSED') then return s; end if;
  update poc.sessions set participants_present = least(2, participants_present + 1) where id = p_session;
  return poc.recompute_session(p_session);
end $$;

create or replace function poc.on_disconnected(p_session uuid, p_event_id text, p_occurred timestamptz)
returns poc.sessions language plpgsql as $$
declare s poc.sessions;
begin
  select * into s from poc.sessions where id = p_session for update;
  if not poc.record_event(p_session, p_event_id, 'participant_left', p_occurred) then return s; end if;
  if s.state not in ('READY','CONNECTING','ACTIVE','RECONNECTING','RECORDING_PAUSED') then return s; end if;
  update poc.sessions set participants_present = greatest(0, participants_present - 1) where id = p_session;
  return poc.recompute_session(p_session);
end $$;

-- EGRESS_ACTIVE verified (initial start or recovery).
create or replace function poc.on_recording_ready(p_session uuid, p_event_id text, p_occurred timestamptz)
returns poc.sessions language plpgsql as $$
declare s poc.sessions;
begin
  select * into s from poc.sessions where id = p_session for update;
  if not poc.record_event(p_session, p_event_id, 'recording_ready', p_occurred) then return s; end if;
  if s.state not in ('READY','CONNECTING','ACTIVE','RECONNECTING','RECORDING_PAUSED') then return s; end if;
  update poc.sessions set recording_ready = true,
         recording_coverage = case when recording_coverage = 'NONE' then 'FULL' else recording_coverage end
   where id = p_session;
  update poc.recording_coverage_gaps set ended_at = now(), resolution = 'RECOVERED'
   where session_id = p_session and ended_at is null;
  return poc.recompute_session(p_session);
end $$;

-- Recording stopped/failed while live (D-016). First interruption: pause + one recovery
-- window. A second interruption ends the session (RECORDING_FAILED).
create or replace function poc.on_recording_interrupted(p_session uuid, p_event_id text, p_occurred timestamptz)
returns poc.sessions language plpgsql as $$
declare s poc.sessions;
begin
  select * into s from poc.sessions where id = p_session for update;
  if not poc.record_event(p_session, p_event_id, 'recording_interrupted', p_occurred) then return s; end if;
  if s.state not in ('ACTIVE','RECONNECTING','RECORDING_PAUSED') or not s.recording_ready then return s; end if;
  update poc.sessions set recording_ready = false, recording_interruptions = recording_interruptions + 1,
         recording_paused_at = now(), recording_coverage = 'PARTIAL'
   where id = p_session returning * into s;
  insert into poc.recording_coverage_gaps(session_id, started_at) values (p_session, now());
  insert into poc.incidents(kind, session_id, detail)
  values ('RECORDING_INTERRUPTED', p_session, jsonb_build_object('interruption', s.recording_interruptions));
  s := poc.recompute_session(p_session);
  if s.recording_interruptions > 1 then
    perform poc.request_termination(p_session, 'RECORDING_FAILED');
    select * into s from poc.sessions where id = p_session;
  end if;
  return s;
end $$;

-- ---------------------------------------------------------------------------
-- Request termination: stop accrual NOW, set ENDING, enqueue a durable job. One tx.
-- Idempotent: a second request for the same session is a no-op.
-- ---------------------------------------------------------------------------
create or replace function poc.request_termination(p_session uuid, p_reason text)
returns uuid language plpgsql as $$
declare s poc.sessions; v_now timestamptz := now(); v_secs int := 0; v_job uuid;
begin
  select * into s from poc.sessions where id = p_session for update;
  if s.state in ('ENDING','COMPLETED','FAILED','CANCELLED','EXPIRED') then
    select id into v_job from poc.termination_jobs where session_id = p_session;
    return v_job;
  end if;
  if s.segment_started_at is not null then
    v_secs := least(s.allowed_seconds - s.delivered_seconds, floor(extract(epoch from v_now - s.segment_started_at))::int);
    update poc.session_segments set disconnected_at = v_now, delivered_seconds = v_secs
     where session_id = p_session and disconnected_at is null;
  end if;
  update poc.sessions set
    state = 'ENDING', state_version = state_version + 1,
    delivered_seconds = delivered_seconds + v_secs,
    segment_started_at = null, deadline_at = null, grace_deadline_at = null, recording_recovery_deadline_at = null,
    termination_reason = p_reason, termination_requested_at = v_now
  where id = p_session;
  update poc.recording_coverage_gaps set ended_at = v_now, resolution = 'SESSION_ENDED'
   where session_id = p_session and ended_at is null;
  insert into poc.termination_jobs(session_id, reason) values (p_session, p_reason)
  on conflict (session_id) do nothing returning id into v_job;
  return v_job;
end $$;

create or replace function poc.session_due_at(s poc.sessions) returns timestamptz language sql immutable as $$
  select least(s.deadline_at, s.grace_deadline_at, s.recording_recovery_deadline_at)
$$;

-- Scheduler step (pg_cron every 2 s): turn due sessions into termination jobs.
create or replace function poc.claim_due_sessions(p_worker text, p_limit int default 100)
returns table(session_id uuid, reason text, job_id uuid) language plpgsql as $$
declare r record;
begin
  for r in
    select s.id,
           case when s.deadline_at is not null and s.deadline_at <= now() then 'ALLOWED_TIME_ELAPSED'
                when s.recording_recovery_deadline_at is not null and s.recording_recovery_deadline_at <= now() then 'RECORDING_FAILED'
                else 'RECONNECTION_GRACE_EXPIRED' end as why
      from poc.sessions s
     where s.state in ('ACTIVE','RECONNECTING','RECORDING_PAUSED')
       and least(s.deadline_at, s.grace_deadline_at, s.recording_recovery_deadline_at) <= now()
     order by least(s.deadline_at, s.grace_deadline_at, s.recording_recovery_deadline_at)
     limit p_limit
     for update skip locked
  loop
    session_id := r.id; reason := r.why;
    job_id := poc.request_termination(r.id, r.why);
    return next;
  end loop;
end $$;

-- ---------------------------------------------------------------------------
-- Enforcer side: claim jobs (lease), then call the provider OUTSIDE any transaction.
-- ---------------------------------------------------------------------------
create or replace function poc.claim_termination_jobs(p_worker text, p_limit int default 20, p_lease_seconds int default 30)
returns table(job_id uuid, session_id uuid, lease_token uuid, attempt int) language plpgsql as $$
begin
  return query
  with c as (
    select j.id from poc.termination_jobs j
     where (j.status = 'PENDING' and j.next_attempt_at <= now())
        or (j.status = 'IN_PROGRESS' and j.lease_expires_at <= now())
     order by j.next_attempt_at
     limit p_limit
     for update skip locked
  )
  update poc.termination_jobs j
     set status = 'IN_PROGRESS', attempts = j.attempts + 1, lease_holder = p_worker,
         lease_token = gen_random_uuid(), lease_expires_at = now() + make_interval(secs => p_lease_seconds)
    from c where j.id = c.id
  returning j.id, j.session_id, j.lease_token, j.attempts;
end $$;

-- Provider confirmed the room is gone (DeleteRoom OK, or room not found).
create or replace function poc.confirm_termination(p_job uuid, p_lease uuid) returns text language plpgsql as $$
declare j poc.termination_jobs;
begin
  select * into j from poc.termination_jobs where id = p_job for update;
  if j.status = 'CONFIRMED' then return 'ALREADY_CONFIRMED'; end if;
  if j.lease_token is distinct from p_lease then return 'STALE_LEASE'; end if;
  update poc.termination_jobs set status = 'CONFIRMED', confirmed_at = now(), lease_token = null where id = p_job;
  perform 1 from poc.sessions where id = j.session_id for update;
  update poc.sessions set
    state = 'COMPLETED', state_version = state_version + 1, ended_at = now(),
    termination_confirmed_at = now(), termination_attempt_count = j.attempts,
    delivered_seconds = least(allowed_seconds, delivered_seconds)
  where id = j.session_id and state = 'ENDING';
  return 'CONFIRMED';
end $$;

-- Provider call failed: back off (1, 2, 4, 8 s, capped at 8 s), escalate after N attempts.
create or replace function poc.fail_termination(p_job uuid, p_lease uuid, p_error text) returns text language plpgsql as $$
declare j poc.termination_jobs;
begin
  select * into j from poc.termination_jobs where id = p_job for update;
  if j.status = 'CONFIRMED' or j.lease_token is distinct from p_lease then return 'STALE_LEASE'; end if;
  update poc.termination_jobs set
    status = 'PENDING', lease_token = null, lease_expires_at = null,
    next_attempt_at = now() + make_interval(secs => least(8, power(2, greatest(j.attempts - 1, 0)))::int),
    last_error = left(p_error, 200),
    escalated_at = case when j.attempts >= poc.termination_escalate_after() then coalesce(escalated_at, now()) else escalated_at end
  where id = p_job;
  update poc.sessions set termination_attempt_count = j.attempts where id = j.session_id;
  if j.attempts = poc.termination_escalate_after() then
    insert into poc.incidents(kind, session_id, detail)
    values ('TERMINATION_ESCALATED', j.session_id, jsonb_build_object('attempts', j.attempts, 'error', left(p_error, 200)));
  end if;
  return case when j.attempts >= poc.termination_escalate_after() then 'ESCALATED' else 'RETRY_SCHEDULED' end;
end $$;

-- ---------------------------------------------------------------------------
-- Reconciliation:
--  * p_live_rooms: session ids whose rooms the provider still lists. Any such session
--    that is not live in the DB gets a termination job (re-opened if it was confirmed),
--    so a room can never outlive its session.
--  * ENDING sessions without a job get one (defensive).
-- Returns the number of jobs (re)enqueued.
-- ---------------------------------------------------------------------------
create or replace function poc.reconcile_terminations(p_live_rooms uuid[]) returns int language plpgsql as $$
declare n int := 0; r record;
begin
  for r in select s.id, s.state from poc.sessions s
            where s.id = any(p_live_rooms)
              and s.state not in ('READY','CONNECTING','ACTIVE','RECONNECTING','RECORDING_PAUSED')
  loop
    insert into poc.termination_jobs(session_id, reason) values (r.id, 'RECONCILIATION_ORPHAN_ROOM')
    on conflict (session_id) do update
      set status = 'PENDING', next_attempt_at = now(), lease_token = null, lease_expires_at = null,
          last_error = 'room still listed by provider after ' || r.state
      where poc.termination_jobs.status = 'CONFIRMED' or poc.termination_jobs.next_attempt_at > now();
    n := n + 1;
  end loop;
  for r in select s.id from poc.sessions s
            where s.state = 'ENDING' and not exists (select 1 from poc.termination_jobs j where j.session_id = s.id)
  loop
    insert into poc.termination_jobs(session_id, reason) select r.id, coalesce(termination_reason, 'RECONCILIATION')
      from poc.sessions where id = r.id;
    n := n + 1;
  end loop;
  return n;
end $$;
