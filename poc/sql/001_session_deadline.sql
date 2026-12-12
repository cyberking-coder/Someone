-- =============================================================================
-- Phase 0 POC — server-authoritative session timer & deadline (PRD §13.4–13.5)
--
-- Feasibility probe only. Schema is a reduced subset of PRD §18; Phase 1/3
-- migrations will supersede it.
--
-- Model:
--   * Delivered time accrues only while BOTH participants are connected AND the
--     recording is ready ("connected segment").
--   * While a segment is open:  deadline_at = segment_start + (allowed - delivered).
--   * While disconnected:       grace_deadline_at = disconnect + min(60s, remaining
--                               total grace of 120s). Delivered time is paused.
--   * A sweeper (pg_cron in production, polling loop in this POC) claims rows
--     whose deadline has passed and terminates the RTC room via the provider API.
--   * Reconciliation caps delivered seconds at allowed seconds, so late
--     termination can never over-bill a customer or over-pay a listener.
--   * All timestamps come from the database clock (now()), never from devices.
-- =============================================================================

create schema if not exists poc;

do $$ begin
  create type poc.session_state as enum (
    'CREATED','CONSENT_PENDING','READY','CONNECTING','ACTIVE','RECONNECTING',
    'ENDING','COMPLETED','FAILED','CANCELLED','EXPIRED');
exception when duplicate_object then null; end $$;

create table if not exists poc.sessions (
  id                  uuid primary key default gen_random_uuid(),
  state               poc.session_state not null default 'CREATED',
  allowed_seconds     integer not null check (allowed_seconds > 0 and allowed_seconds <= 3600),
  delivered_seconds   integer not null default 0 check (delivered_seconds >= 0),
  grace_used_seconds  integer not null default 0 check (grace_used_seconds >= 0),
  segment_started_at  timestamptz,
  disconnected_at     timestamptz,
  deadline_at         timestamptz,
  grace_deadline_at   timestamptz,
  started_at          timestamptz,
  ended_at            timestamptz,
  termination_reason  text,
  claimed_by          text,
  claimed_at          timestamptz,
  check (delivered_seconds <= allowed_seconds)
);

create table if not exists poc.session_segments (
  id               uuid primary key default gen_random_uuid(),
  session_id       uuid not null references poc.sessions(id),
  connected_at     timestamptz not null,
  disconnected_at  timestamptz,
  delivered_seconds integer check (delivered_seconds >= 0)
);
-- at most one open segment per session
create unique index if not exists session_one_open_segment
  on poc.session_segments(session_id) where disconnected_at is null;

create table if not exists poc.session_events (
  id                uuid primary key default gen_random_uuid(),
  session_id        uuid not null references poc.sessions(id),
  provider_event_id text not null unique,     -- dedupe duplicate webhooks
  event_type        text not null,
  occurred_at       timestamptz not null,     -- provider timestamp
  received_at       timestamptz not null default now()
);

create index if not exists sessions_due_idx
  on poc.sessions (coalesce(deadline_at, grace_deadline_at))
  where state in ('ACTIVE','RECONNECTING');

-- Constants (PRD §13.5)
create or replace function poc.reconnect_window() returns integer language sql immutable as 'select 60';
create or replace function poc.reconnect_total_grace() returns integer language sql immutable as 'select 120';

-- ---------------------------------------------------------------------------
-- Both participants connected + recording ready => open a delivered segment.
-- Idempotent on provider_event_id. Uses server clock for accounting; the
-- provider timestamp is retained for audit/out-of-order reconciliation.
-- ---------------------------------------------------------------------------
create or replace function poc.on_connected(p_session uuid, p_event_id text, p_occurred timestamptz)
returns poc.sessions language plpgsql as $$
declare s poc.sessions; v_now timestamptz := now();
begin
  insert into poc.session_events(session_id, provider_event_id, event_type, occurred_at)
  values (p_session, p_event_id, 'both_connected', p_occurred)
  on conflict (provider_event_id) do nothing;
  if not found then
    select * into s from poc.sessions where id = p_session; return s;  -- duplicate
  end if;

  select * into s from poc.sessions where id = p_session for update;
  if s.state not in ('READY','CONNECTING','RECONNECTING') then
    return s;  -- ignore late/out-of-order connect for ended sessions
  end if;

  if s.state = 'RECONNECTING' then
    s.grace_used_seconds := least(poc.reconnect_total_grace(),
      s.grace_used_seconds + ceil(extract(epoch from v_now - s.disconnected_at))::int);
  end if;

  insert into poc.session_segments(session_id, connected_at) values (p_session, v_now);
  update poc.sessions set
    state = 'ACTIVE',
    started_at = coalesce(started_at, v_now),
    segment_started_at = v_now,
    disconnected_at = null,
    grace_deadline_at = null,
    grace_used_seconds = s.grace_used_seconds,
    deadline_at = v_now + make_interval(secs => allowed_seconds - delivered_seconds)
  where id = p_session returning * into s;
  return s;
end $$;

-- ---------------------------------------------------------------------------
-- Either participant dropped => close segment, pause accrual, start grace.
-- ---------------------------------------------------------------------------
create or replace function poc.on_disconnected(p_session uuid, p_event_id text, p_occurred timestamptz)
returns poc.sessions language plpgsql as $$
declare s poc.sessions; v_now timestamptz := now(); v_secs int; v_grace int;
begin
  insert into poc.session_events(session_id, provider_event_id, event_type, occurred_at)
  values (p_session, p_event_id, 'participant_left', p_occurred)
  on conflict (provider_event_id) do nothing;
  if not found then select * into s from poc.sessions where id = p_session; return s; end if;

  select * into s from poc.sessions where id = p_session for update;
  if s.state <> 'ACTIVE' then return s; end if;

  v_secs := least(s.allowed_seconds - s.delivered_seconds,
                  floor(extract(epoch from v_now - s.segment_started_at))::int);
  update poc.session_segments set disconnected_at = v_now, delivered_seconds = v_secs
   where session_id = p_session and disconnected_at is null;

  v_grace := least(poc.reconnect_window(), poc.reconnect_total_grace() - s.grace_used_seconds);
  update poc.sessions set
    state = 'RECONNECTING',
    delivered_seconds = delivered_seconds + v_secs,
    segment_started_at = null,
    deadline_at = null,
    disconnected_at = v_now,
    grace_deadline_at = v_now + make_interval(secs => greatest(v_grace, 0))
  where id = p_session returning * into s;
  return s;
end $$;

-- ---------------------------------------------------------------------------
-- Sweeper claim: atomically pick due sessions and move them to ENDING.
-- SKIP LOCKED lets several sweepers run without double-processing.
-- ---------------------------------------------------------------------------
create or replace function poc.claim_due_sessions(p_worker text, p_limit int default 50)
returns table(session_id uuid, reason text) language plpgsql as $$
begin
  return query
  with due as (
    select s.id,
           case when s.state = 'ACTIVE' then 'ALLOWED_TIME_ELAPSED'
                else 'RECONNECTION_GRACE_EXPIRED' end as why
      from poc.sessions s
     where s.state in ('ACTIVE','RECONNECTING')
       and coalesce(s.deadline_at, s.grace_deadline_at) <= now()
     order by coalesce(s.deadline_at, s.grace_deadline_at)
     limit p_limit
     for update skip locked
  )
  update poc.sessions s
     set state = 'ENDING', termination_reason = due.why,
         claimed_by = p_worker, claimed_at = now()
    from due where s.id = due.id
  returning s.id, due.why;
end $$;

-- ---------------------------------------------------------------------------
-- Reconciliation after the provider confirms the room is gone.
-- Delivered time is capped at allowed time regardless of termination latency.
-- ---------------------------------------------------------------------------
create or replace function poc.complete_session(p_session uuid)
returns poc.sessions language plpgsql as $$
declare s poc.sessions; v_now timestamptz := now(); v_secs int := 0;
begin
  select * into s from poc.sessions where id = p_session for update;
  if s.state in ('COMPLETED','FAILED','CANCELLED','EXPIRED') then return s; end if;

  if s.segment_started_at is not null then
    v_secs := least(s.allowed_seconds - s.delivered_seconds,
                    floor(extract(epoch from v_now - s.segment_started_at))::int);
    update poc.session_segments set disconnected_at = v_now, delivered_seconds = v_secs
     where session_id = p_session and disconnected_at is null;
  end if;

  update poc.sessions set
    state = 'COMPLETED',
    delivered_seconds = least(allowed_seconds, delivered_seconds + v_secs),
    segment_started_at = null, deadline_at = null, grace_deadline_at = null,
    ended_at = v_now
  where id = p_session returning * into s;
  return s;
end $$;
