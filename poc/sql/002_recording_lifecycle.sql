-- =============================================================================
-- Phase 0 POC — recording retention, deletion and evidence preservation, v2
-- (Founder Decision D-005, approved 2026-12-13; PRD §14.7–14.10 as amended).
-- Feasibility probe; superseded by Phase 4 migrations. v1 is in git history.
--
-- Protocol: claim -> confirm(commit) -> delete -> verify -> complete
--
--   UPLOADED/VERIFIED --claim--------------> DELETION_CLAIMED   (lease + fencing token)
--   DELETION_CLAIMED  --confirm(fence)-----> DELETION_COMMITTED (point of no return)
--   DELETION_COMMITTED--complete(fence, deleted & verified absent)--> DELETED
--
--  * Every claim takes a NEW fencing token from a monotonic sequence. A worker whose
--    lease was reclaimed holds an old token, and every call it makes is rejected
--    (STALE_FENCE) and audited.
--  * Leases expire (DB clock only). An expired DELETION_CLAIMED row is reclaimable.
--    An expired DELETION_COMMITTED row is reclaimed to RESUME deletion (delete is
--    idempotent) or, if a hold arrived after commit, to VERIFY_ONLY (HEAD, no delete).
--  * Hard invariant (trigger): a row can never enter DELETION_COMMITTED while an
--    active hold exists, DELETED is reachable only from DELETION_COMMITTED, and
--    DELETED is terminal. Holds are taken under the same row lock as commit.
--  * create_safety_report() inserts the report and the holds for every recording of
--    the session in ONE transaction.
--  * Residual window: a hold accepted after commit, while the R2 delete is in flight.
--    If the object survives (delete failed / not yet issued) it is PRESERVED instead;
--    if it is gone, the hold outcome is EVIDENCE_UNAVAILABLE and the reporter is told.
--  * Every attempt — accepted or rejected — writes an audit row.
--  * Worker rules: report p_object_present only from a HEAD issued after a delete call
--    that returned a definitive response. On timeout/unknown, report nothing and let the
--    lease expire. A committed lease (default 960 s) exceeds the worker's maximum
--    invocation time, so no stale deleter survives a reclaim.
-- =============================================================================

create schema if not exists poc;

-- POC only: reset v1 objects so this file can be re-applied.
do $$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'poc' and p.proname in ('claim_cleanup_jobs','confirm_deletion','complete_cleanup_job',
              'place_evidence_hold','mark_preserved','mark_uploaded','create_safety_report','fence_rejection','authorize_evidence_playback')
  loop execute 'drop function ' || f || ' cascade'; end loop;
end $$;
drop table if exists poc.evidence_access_log cascade;
drop table if exists poc.evidence_holds cascade;
drop table if exists poc.safety_reports cascade;
drop table if exists poc.call_recordings cascade;
drop type if exists poc.recording_status cascade;

create type poc.recording_status as enum (
  'REQUESTED','STARTING','RECORDING','FINALISING','UPLOADED','VERIFIED',
  'PRESERVATION_PENDING','PRESERVED','DELETION_CLAIMED','DELETION_COMMITTED','DELETED','FAILED');

create sequence if not exists poc.fence_seq;

create table poc.call_recordings (
  id                     uuid primary key default gen_random_uuid(),
  session_id             uuid not null,
  provider_egress_id     text unique,
  bucket                 text not null,
  object_key             text not null unique,
  format                 text not null default 'ogg/opus',
  size_bytes             bigint check (size_bytes >= 0),
  sha256_hex             text check (sha256_hex ~ '^[0-9a-f]{64}$'),
  status                 poc.recording_status not null default 'REQUESTED',
  expires_at             timestamptz,
  -- deletion lease (D-005)
  fence                  bigint,
  lease_holder           text,
  lease_expires_at       timestamptz,
  deletion_claimed_at    timestamptz,
  deletion_committed_at  timestamptz,
  deletion_attempts      int not null default 0 check (deletion_attempts >= 0),
  deleted_at             timestamptz,
  recording_started_at   timestamptz,
  recording_ended_at     timestamptz,
  -- evidence copy (D-017 chain of custody). Hashes are computed server-side over the bytes;
  -- the S3/R2 ETag is never used as a substitute for SHA-256.
  evidence_bucket        text,
  evidence_object_key    text,
  evidence_sha256_hex    text check (evidence_sha256_hex ~ '^[0-9a-f]{64}$'),
  evidence_size_bytes    bigint check (evidence_size_bytes >= 0),
  preserved_at           timestamptz,
  consent_record_ids     uuid[] not null default '{}',
  check (object_key ~ '^recordings/[0-9]{4}/[0-9]{2}/[0-9]{2}/[0-9a-f-]{36}/[0-9a-f-]{36}\.ogg$'),
  check (evidence_object_key is null or
         evidence_object_key ~ '^evidence/[0-9a-f-]{36}/[0-9a-f-]{36}\.ogg$'),
  check (status <> 'PRESERVED' or (evidence_object_key is not null and sha256_hex is not null
         and evidence_sha256_hex = sha256_hex and evidence_size_bytes = size_bytes and preserved_at is not null)),
  check (status not in ('DELETION_CLAIMED','DELETION_COMMITTED') or fence is not null)
);
create index call_recordings_session on poc.call_recordings(session_id);
create index call_recordings_cleanup on poc.call_recordings(expires_at)
  where status in ('UPLOADED','VERIFIED','DELETION_CLAIMED','DELETION_COMMITTED');

create table poc.safety_reports (
  id               uuid primary key default gen_random_uuid(),
  session_id       uuid not null,
  reporter_id      uuid not null,
  category         text not null,
  idempotency_key  text not null unique,
  created_at       timestamptz not null default now()
);

create table poc.evidence_holds (
  id            uuid primary key default gen_random_uuid(),
  recording_id  uuid not null references poc.call_recordings(id),
  report_id     uuid references poc.safety_reports(id),
  case_id       uuid not null,
  reason        text not null,
  active        boolean not null default true,
  outcome       text not null,   -- PRESERVATION_PENDING | HOLD_PENDING_UPLOAD | ALREADY_HELD |
                                 -- EVIDENCE_MAY_BE_UNAVAILABLE | EVIDENCE_UNAVAILABLE | PRESERVED
  created_at    timestamptz not null default now(),
  released_at   timestamptz,
  released_by   uuid
);
create index evidence_holds_active on poc.evidence_holds(recording_id) where active;

create table if not exists poc.audit_logs (
  id            bigserial primary key,
  actor         text not null,
  action        text not null,
  resource_id   uuid,
  detail        jsonb not null default '{}',
  created_at    timestamptz not null default now()
);

create or replace function poc.has_active_hold(p_recording uuid) returns boolean
language sql stable as $$
  select exists (select 1 from poc.evidence_holds h where h.recording_id = p_recording and h.active)
$$;

create or replace function poc.audit(p_actor text, p_action text, p_rec uuid, p_detail jsonb default '{}')
returns void language sql as $$
  insert into poc.audit_logs(actor, action, resource_id, detail) values (p_actor, p_action, p_rec, p_detail)
$$;

-- ---------------------------------------------------------------------------
-- Hard invariants, independent of the functions below.
-- ---------------------------------------------------------------------------
create or replace function poc.trg_recording_guard() returns trigger language plpgsql as $$
begin
  if old.status = 'DELETED' and new.status <> 'DELETED' then
    raise exception 'RECORDING_DELETED_IS_TERMINAL' using errcode = 'P0001';
  end if;
  if new.status = 'DELETION_COMMITTED' and old.status <> 'DELETION_COMMITTED'
     and poc.has_active_hold(new.id) then
    raise exception 'EVIDENCE_HOLD_ACTIVE: cannot commit deletion of % under hold', new.id using errcode = 'P0001';
  end if;
  if new.status = 'DELETED' and old.status <> 'DELETED' and old.status <> 'DELETION_COMMITTED' then
    raise exception 'DELETED_REQUIRES_COMMIT: % -> DELETED', old.status using errcode = 'P0001';
  end if;
  return new;
end $$;
create trigger recording_guard before update on poc.call_recordings
  for each row execute function poc.trg_recording_guard();

-- ---------------------------------------------------------------------------
-- Upload completion. If a hold already exists, go straight to preservation.
-- ---------------------------------------------------------------------------
create or replace function poc.mark_uploaded(p_recording uuid, p_size bigint, p_sha256 text, p_expires_at timestamptz)
returns text language plpgsql as $$
declare r poc.call_recordings;
begin
  select * into r from poc.call_recordings where id = p_recording for update;
  if not found then return 'NO_RECORDING'; end if;
  if r.status not in ('REQUESTED','STARTING','RECORDING','FINALISING','UPLOADED') then
    perform poc.audit('recorder', 'recording.upload_rejected', p_recording, jsonb_build_object('status', r.status));
    return 'INVALID_STATE';
  end if;
  update poc.call_recordings
     set size_bytes = p_size, sha256_hex = p_sha256, expires_at = p_expires_at,
         status = case when poc.has_active_hold(p_recording) then 'PRESERVATION_PENDING'::poc.recording_status else 'VERIFIED'::poc.recording_status end
   where id = p_recording returning * into r;
  perform poc.audit('recorder', 'recording.verified', p_recording, jsonb_build_object('status', r.status));
  return r.status::text;
end $$;

-- ---------------------------------------------------------------------------
-- 1. CLAIM. Returns phase:
--    DELETE       new claim (DELETION_CLAIMED) or reclaim of expired claim
--    RESUME       expired DELETION_COMMITTED, no hold: re-issue delete + verify
--    VERIFY_ONLY  expired DELETION_COMMITTED with a hold: HEAD only, never delete
-- ---------------------------------------------------------------------------
create or replace function poc.claim_cleanup_jobs(p_worker text, p_limit int default 12, p_lease_seconds int default 120)
returns table(recording_id uuid, bucket text, object_key text, fence bigint, phase text)
language plpgsql as $$
begin
  if p_lease_seconds < 1 or p_lease_seconds > 900 then raise exception 'lease out of range'; end if;
  return query
  with c as (
    select r.id, r.status as old_status, r.fence as old_fence from poc.call_recordings r
     where (r.status in ('UPLOADED','VERIFIED') and r.expires_at <= now() and not poc.has_active_hold(r.id))
        or (r.status in ('DELETION_CLAIMED','DELETION_COMMITTED') and r.lease_expires_at <= now())
     order by r.expires_at
     limit p_limit
     for update of r skip locked
  ), u as (
    update poc.call_recordings r
       set status = case when c.old_status = 'DELETION_COMMITTED' then 'DELETION_COMMITTED'::poc.recording_status
                         else 'DELETION_CLAIMED'::poc.recording_status end,
           fence = nextval('poc.fence_seq'),
           lease_holder = p_worker,
           lease_expires_at = now() + make_interval(secs => p_lease_seconds),
           deletion_claimed_at = now(),
           deletion_attempts = r.deletion_attempts + 1
      from c where r.id = c.id
    returning r.id, r.bucket, r.object_key, r.fence,
              case when c.old_status <> 'DELETION_COMMITTED' then 'DELETE'
                   when poc.has_active_hold(r.id) then 'VERIFY_ONLY'
                   else 'RESUME' end as phase,
              c.old_status, c.old_fence
  ), a as (
    insert into poc.audit_logs(actor, action, resource_id, detail)
    select p_worker, 'cleanup.claimed', u.id,
           jsonb_build_object('fence', u.fence, 'phase', u.phase, 'from', u.old_status, 'superseded_fence', u.old_fence)
      from u
  )
  select u.id, u.bucket, u.object_key, u.fence, u.phase from u;
end $$;

-- Shared fence check. Returns null when OK, otherwise the rejection code.
create or replace function poc.fence_rejection(r poc.call_recordings, p_fence bigint, p_want poc.recording_status)
returns text language sql stable as $$
  select case
    when r.id is null then 'NO_RECORDING'
    when r.fence is distinct from p_fence then 'STALE_FENCE'
    when r.status <> p_want then 'INVALID_STATE'
    when r.lease_expires_at <= now() then 'LEASE_EXPIRED'
    else null end
$$;

-- ---------------------------------------------------------------------------
-- 2. CONFIRM (commit). Must be called immediately before the R2 delete.
--    Returns COMMITTED | STALE_FENCE | LEASE_EXPIRED | HELD | INVALID_STATE.
-- ---------------------------------------------------------------------------
--    The committed lease must outlive the longest possible worker invocation
--    (p_commit_lease_seconds > platform wall-clock limit), so that when a committed
--    row is reclaimed no stale worker can still be about to issue its R2 delete.
--    Fencing alone cannot stop a late delete because R2 does not check fences.
create or replace function poc.confirm_deletion(p_recording uuid, p_fence bigint, p_worker text default 'cleanup-worker',
                                                p_commit_lease_seconds int default 960)
returns text language plpgsql as $$
declare r poc.call_recordings; rej text;
begin
  select * into r from poc.call_recordings where id = p_recording for update;
  rej := poc.fence_rejection(r, p_fence, 'DELETION_CLAIMED');
  if rej is null and poc.has_active_hold(p_recording) then rej := 'HELD'; end if;
  if rej is not null then
    perform poc.audit(p_worker, 'cleanup.confirm_rejected', p_recording, jsonb_build_object('fence', p_fence, 'reason', rej));
    return rej;
  end if;
  update poc.call_recordings
     set status = 'DELETION_COMMITTED', deletion_committed_at = now(),
         lease_expires_at = now() + make_interval(secs => p_commit_lease_seconds)
   where id = p_recording;
  perform poc.audit(p_worker, 'cleanup.committed', p_recording, jsonb_build_object('fence', p_fence));
  return 'COMMITTED';
end $$;

-- ---------------------------------------------------------------------------
-- 3. COMPLETE. p_deleted: the delete call succeeded (or was skipped in VERIFY_ONLY);
--    p_object_present: the verifying HEAD found the object.
--    Fence must match; an expired lease is still accepted while nobody re-claimed
--    (the fence would have changed), because the outcome is a fact about R2.
-- ---------------------------------------------------------------------------
create or replace function poc.complete_cleanup_job(p_recording uuid, p_fence bigint, p_object_present boolean,
                                                    p_error text default null, p_worker text default 'cleanup-worker')
returns text language plpgsql as $$
declare r poc.call_recordings; held boolean; rej text;
begin
  select * into r from poc.call_recordings where id = p_recording for update;
  rej := case when r.id is null then 'NO_RECORDING'
              when r.fence is distinct from p_fence then 'STALE_FENCE'
              when r.status <> 'DELETION_COMMITTED' then 'INVALID_STATE' end;
  if rej is not null then
    perform poc.audit(p_worker, 'cleanup.complete_rejected', p_recording, jsonb_build_object('fence', p_fence, 'reason', rej));
    return rej;
  end if;
  held := poc.has_active_hold(p_recording);

  if not p_object_present then
    update poc.call_recordings set status = 'DELETED', deleted_at = now(), lease_expires_at = null, lease_holder = null
     where id = p_recording;
    if held then
      update poc.evidence_holds set outcome = 'EVIDENCE_UNAVAILABLE' where recording_id = p_recording and active;
      perform poc.audit(p_worker, 'recording.deleted_before_hold_applied', p_recording, jsonb_build_object('fence', p_fence));
      return 'DELETED_EVIDENCE_UNAVAILABLE';
    end if;
    perform poc.audit(p_worker, 'recording.deleted', p_recording, jsonb_build_object('fence', p_fence));
    return 'DELETED';
  end if;

  -- Object still exists.
  if held then
    -- Preservation beats deletion even after commit, as long as the object survived.
    update poc.call_recordings
       set status = 'PRESERVATION_PENDING', lease_expires_at = null, lease_holder = null,
           deletion_committed_at = null
     where id = p_recording;
    update poc.evidence_holds set outcome = 'PRESERVATION_PENDING' where recording_id = p_recording and active;
    perform poc.audit(p_worker, 'cleanup.aborted_for_hold', p_recording, jsonb_build_object('fence', p_fence));
    return 'PRESERVATION_PENDING';
  end if;
  -- Delete failed or not yet visible: stay committed, release lease for a retry.
  update poc.call_recordings set lease_expires_at = now() where id = p_recording;
  perform poc.audit(p_worker, 'cleanup.delete_failed', p_recording, jsonb_build_object('fence', p_fence, 'error', left(coalesce(p_error, ''), 200)));
  return 'RETRY';
end $$;

-- ---------------------------------------------------------------------------
-- Hold placement (internal; callers hold no other locks). Same row lock as confirm.
-- ---------------------------------------------------------------------------
create or replace function poc.place_evidence_hold(p_recording uuid, p_case uuid, p_reason text, p_report uuid default null)
returns text language plpgsql as $$
declare r poc.call_recordings; res text;
begin
  select * into r from poc.call_recordings where id = p_recording for update;
  if not found then return 'NO_RECORDING'; end if;

  res := case
    when r.status in ('DELETED','FAILED') then 'EVIDENCE_UNAVAILABLE'
    when r.status = 'DELETION_COMMITTED' then 'EVIDENCE_MAY_BE_UNAVAILABLE'
    when r.status in ('REQUESTED','STARTING','RECORDING','FINALISING') then 'HOLD_PENDING_UPLOAD'
    when r.status in ('PRESERVATION_PENDING','PRESERVED') then 'ALREADY_HELD'
    else 'PRESERVATION_PENDING' end;   -- UPLOADED, VERIFIED, DELETION_CLAIMED

  insert into poc.evidence_holds(recording_id, report_id, case_id, reason, outcome)
  values (p_recording, p_report, p_case, p_reason, res);

  if res = 'PRESERVATION_PENDING' then
    -- voids any uncommitted claim: the old fence can no longer confirm
    update poc.call_recordings
       set status = 'PRESERVATION_PENDING', fence = null, lease_holder = null, lease_expires_at = null
     where id = p_recording;
  end if;
  perform poc.audit('safety', 'evidence.hold_placed', p_recording,
                    jsonb_build_object('case_id', p_case, 'outcome', res, 'from', r.status));
  return res;
end $$;

-- ---------------------------------------------------------------------------
-- Atomic safety report: report + holds on every recording of the session, one tx.
-- Idempotent on p_idempotency_key.
-- ---------------------------------------------------------------------------
create or replace function poc.create_safety_report(p_session uuid, p_reporter uuid, p_category text, p_idempotency_key text)
returns jsonb language plpgsql as $$
declare rep poc.safety_reports; rec record; outcomes jsonb := '[]'; case_id uuid := gen_random_uuid();
begin
  insert into poc.safety_reports(session_id, reporter_id, category, idempotency_key)
  values (p_session, p_reporter, p_category, p_idempotency_key)
  on conflict (idempotency_key) do nothing
  returning * into rep;
  if rep.id is null then
    select * into rep from poc.safety_reports where idempotency_key = p_idempotency_key;
    if rep.session_id <> p_session or rep.reporter_id <> p_reporter then
      raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode = 'P0001';
    end if;
    return jsonb_build_object('report_id', rep.id, 'replayed', true,
      'holds', (select coalesce(jsonb_agg(jsonb_build_object('recording_id', h.recording_id, 'outcome', h.outcome)), '[]')
                  from poc.evidence_holds h where h.report_id = rep.id));
  end if;
  -- lock order: by recording id, to avoid deadlocks between concurrent reports
  for rec in select id from poc.call_recordings where session_id = p_session order by id loop
    outcomes := outcomes || jsonb_build_object('recording_id', rec.id,
                  'outcome', poc.place_evidence_hold(rec.id, case_id, 'safety_report:' || p_category, rep.id));
  end loop;
  perform poc.audit('safety', 'safety_report.created', rep.id, jsonb_build_object('session_id', p_session, 'holds', jsonb_array_length(outcomes)));
  return jsonb_build_object('report_id', rep.id, 'replayed', false, 'holds', outcomes);
end $$;

-- Mark preserved only after the evidence copy is verified (server-side SHA-256 of the
-- copy equals the source hash, and sizes match). Until then the source is never deleted.
create or replace function poc.mark_preserved(p_recording uuid, p_evidence_bucket text, p_evidence_key text,
                                              p_evidence_sha256 text, p_evidence_size bigint default null)
returns text language plpgsql as $$
declare r poc.call_recordings;
begin
  select * into r from poc.call_recordings where id = p_recording for update;
  if r.status <> 'PRESERVATION_PENDING' then
    perform poc.audit('safety', 'evidence.preserve_rejected', p_recording, jsonb_build_object('status', r.status));
    return 'INVALID_STATE';
  end if;
  if r.sha256_hex is distinct from p_evidence_sha256 or (p_evidence_size is not null and p_evidence_size is distinct from r.size_bytes) then
    perform poc.audit('safety', 'evidence.hash_mismatch', p_recording, '{}');
    return 'HASH_MISMATCH';
  end if;
  update poc.call_recordings set status = 'PRESERVED', preserved_at = now(),
         evidence_bucket = p_evidence_bucket, evidence_object_key = p_evidence_key,
         evidence_sha256_hex = p_evidence_sha256, evidence_size_bytes = coalesce(p_evidence_size, r.size_bytes)
   where id = p_recording;
  update poc.evidence_holds set outcome = 'PRESERVED' where recording_id = p_recording and active;
  perform poc.audit('safety', 'evidence.preserved', p_recording, jsonb_build_object('sha256', p_evidence_sha256));
  return 'PRESERVED';
end $$;

-- ---------------------------------------------------------------------------
-- D-017 evidence access: every playback authorisation attempt is logged, granted or not.
-- Requires: investigator role, MFA verified for this auth session, a case reference that
-- matches an active hold on this recording, and a PRESERVED copy. Support agents never.
-- Returns GRANTED or the refusal reason; the caller issues a ≤60 s URL only on GRANTED.
-- ---------------------------------------------------------------------------
create table poc.evidence_access_log (
  id            bigserial primary key,
  recording_id  uuid not null,
  actor_id      uuid not null,
  actor_role    text not null,
  case_id       uuid,
  mfa_verified  boolean not null,
  outcome       text not null,
  created_at    timestamptz not null default now()
);
create or replace function poc.evidence_access_log_immutable() returns trigger language plpgsql as $$
begin raise exception 'EVIDENCE_ACCESS_LOG_APPEND_ONLY' using errcode = 'P0001'; end $$;
create trigger evidence_access_log_append_only before update or delete on poc.evidence_access_log
  for each row execute function poc.evidence_access_log_immutable();

create or replace function poc.authorize_evidence_playback(p_recording uuid, p_actor uuid, p_role text, p_case uuid, p_mfa boolean)
returns text language plpgsql as $$
declare r poc.call_recordings; res text;
begin
  select * into r from poc.call_recordings where id = p_recording;
  res := case
    when p_role not in ('safety_investigator','super_admin') then 'ROLE_NOT_PERMITTED'
    when not coalesce(p_mfa, false) then 'MFA_REQUIRED'
    when p_case is null then 'CASE_REFERENCE_REQUIRED'
    when r.id is null then 'NO_RECORDING'
    when not exists (select 1 from poc.evidence_holds h where h.recording_id = p_recording and h.case_id = p_case and h.active) then 'CASE_NOT_LINKED'
    when r.status <> 'PRESERVED' then 'NOT_PRESERVED'
    else 'GRANTED' end;
  insert into poc.evidence_access_log(recording_id, actor_id, actor_role, case_id, mfa_verified, outcome)
  values (p_recording, p_actor, p_role, p_case, coalesce(p_mfa, false), res);
  return res;
end $$;
