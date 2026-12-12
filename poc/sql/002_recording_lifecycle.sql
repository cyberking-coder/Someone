-- =============================================================================
-- Phase 0 POC — recording retention, deletion and evidence preservation
-- (PRD §14.7–14.10). Feasibility probe; superseded by Phase 4 migrations.
--
-- Race-safety design ("preservation beats deletion"):
--
--   VERIFIED --claim (expired, no active hold)--> DELETION_PENDING (lease token)
--   DELETION_PENDING --confirm_deletion(token)--> deletion_confirmed_at set
--        (only if still DELETION_PENDING with the same token and no active hold;
--         the worker must call this IMMEDIATELY before issuing the R2 delete)
--   DELETION_PENDING --complete(token, ok)-------> DELETED
--
--   place_evidence_hold() takes the same row lock:
--     * any state before deletion confirmation  -> PRESERVATION_PENDING, lease voided
--     * after confirmation (delete in flight)    -> hold recorded, returns
--       'EVIDENCE_MAY_BE_UNAVAILABLE'; complete() then reports the truth.
--
--   Because claim requires expiry (24h after session) AND no active hold under
--   the row lock, any report accepted before expiry always wins. The residual
--   window (post-expiry, between confirm and the R2 delete call) is bounded by a
--   single HTTP request and is disclosed honestly to the reporter.
-- =============================================================================

create schema if not exists poc;

do $$ begin
  create type poc.recording_status as enum (
    'REQUESTED','STARTING','RECORDING','FINALISING','UPLOADED','VERIFIED',
    'PRESERVATION_PENDING','PRESERVED','DELETION_PENDING','DELETED','FAILED');
exception when duplicate_object then null; end $$;

create table if not exists poc.call_recordings (
  id                    uuid primary key default gen_random_uuid(),
  session_id            uuid not null,
  provider_egress_id    text unique,
  bucket                text not null,
  object_key            text not null unique,
  format                text not null default 'ogg/opus',
  size_bytes            bigint check (size_bytes >= 0),
  sha256_hex            text check (sha256_hex ~ '^[0-9a-f]{64}$'),
  status                poc.recording_status not null default 'REQUESTED',
  expires_at            timestamptz,
  deletion_lease        uuid,
  deletion_claimed_at   timestamptz,
  deletion_confirmed_at timestamptz,
  deleted_at            timestamptz,
  evidence_bucket       text,
  evidence_object_key   text,
  -- object keys must never carry PII: enforce the PRD key shape
  check (object_key ~ '^recordings/[0-9]{4}/[0-9]{2}/[0-9]{2}/[0-9a-f-]{36}/[0-9a-f-]{36}\.ogg$'),
  check (evidence_object_key is null or
         evidence_object_key ~ '^evidence/[0-9a-f-]{36}/[0-9a-f-]{36}\.ogg$')
);

create table if not exists poc.evidence_holds (
  id            uuid primary key default gen_random_uuid(),
  recording_id  uuid not null references poc.call_recordings(id),
  case_id       uuid not null,
  reason        text not null,
  active        boolean not null default true,
  created_at    timestamptz not null default now(),
  released_at   timestamptz,
  released_by   uuid
);
create index if not exists evidence_holds_active on poc.evidence_holds(recording_id) where active;

create table if not exists poc.audit_logs (
  id            bigserial primary key,
  actor         text not null,
  action        text not null,
  resource_id   uuid,
  detail        jsonb not null default '{}',
  created_at    timestamptz not null default now()
);

-- Hard invariant: never mark DELETED while an active hold exists.
create or replace function poc.trg_no_delete_under_hold() returns trigger language plpgsql as $$
begin
  if new.status = 'DELETED' and old.status is distinct from 'DELETED'
     and exists (select 1 from poc.evidence_holds h where h.recording_id = new.id and h.active)
     and new.evidence_object_key is null then
    raise exception 'EVIDENCE_HOLD_ACTIVE: cannot delete recording % under active hold without preserved copy', new.id
      using errcode = 'P0001';
  end if;
  return new;
end $$;
drop trigger if exists no_delete_under_hold on poc.call_recordings;
create trigger no_delete_under_hold before update on poc.call_recordings
  for each row execute function poc.trg_no_delete_under_hold();

-- ---------------------------------------------------------------------------
-- 1. Worker claims expired recordings (lease-based, SKIP LOCKED).
--    Stale leases (worker crashed before confirm) are reclaimable after 10 min.
-- ---------------------------------------------------------------------------
create or replace function poc.claim_cleanup_jobs(p_limit int default 25)
returns table(recording_id uuid, bucket text, object_key text, lease uuid)
language plpgsql as $$
begin
  return query
  with c as (
    select r.id from poc.call_recordings r
     where r.expires_at <= now()
       and (r.status in ('UPLOADED','VERIFIED')
            or (r.status = 'DELETION_PENDING'
                and r.deletion_confirmed_at is null
                and r.deletion_claimed_at < now() - interval '10 minutes'))
       and not exists (select 1 from poc.evidence_holds h where h.recording_id = r.id and h.active)
     order by r.expires_at
     limit p_limit
     for update of r skip locked
  )
  update poc.call_recordings r
     set status = 'DELETION_PENDING', deletion_lease = gen_random_uuid(),
         deletion_claimed_at = now(), deletion_confirmed_at = null
    from c where r.id = c.id
  returning r.id, r.bucket, r.object_key, r.deletion_lease;
end $$;

-- ---------------------------------------------------------------------------
-- 2. Worker confirms right before calling R2 delete. Returns false => skip.
-- ---------------------------------------------------------------------------
create or replace function poc.confirm_deletion(p_recording uuid, p_lease uuid)
returns boolean language plpgsql as $$
declare r poc.call_recordings;
begin
  select * into r from poc.call_recordings where id = p_recording for update;
  if r.status <> 'DELETION_PENDING' or r.deletion_lease is distinct from p_lease
     or r.deletion_confirmed_at is not null
     or exists (select 1 from poc.evidence_holds h where h.recording_id = r.id and h.active) then
    return false;
  end if;
  update poc.call_recordings set deletion_confirmed_at = now() where id = p_recording;
  return true;
end $$;

-- ---------------------------------------------------------------------------
-- 3. Worker reports result of R2 delete + HEAD verification.
-- ---------------------------------------------------------------------------
create or replace function poc.complete_cleanup_job(p_recording uuid, p_lease uuid, p_deleted boolean, p_error text default null)
returns text language plpgsql as $$
declare r poc.call_recordings;
begin
  select * into r from poc.call_recordings where id = p_recording for update;
  if r.deletion_lease is distinct from p_lease then return 'STALE_LEASE'; end if;

  if p_deleted then
    if exists (select 1 from poc.evidence_holds h where h.recording_id = r.id and h.active) then
      -- hold arrived after confirmation; object is gone. Record the truth.
      update poc.call_recordings set status = 'FAILED', deleted_at = now(), deletion_lease = null
       where id = p_recording;
      insert into poc.audit_logs(actor, action, resource_id, detail)
      values ('cleanup-worker', 'recording.deleted_before_hold_applied', p_recording, '{}');
      return 'DELETED_EVIDENCE_UNAVAILABLE';
    end if;
    update poc.call_recordings set status = 'DELETED', deleted_at = now(), deletion_lease = null
     where id = p_recording;
    insert into poc.audit_logs(actor, action, resource_id) values ('cleanup-worker', 'recording.deleted', p_recording);
    return 'DELETED';
  else
    -- recoverable failure: release lease so it is retried on a later run
    update poc.call_recordings set status = 'VERIFIED', deletion_lease = null,
           deletion_claimed_at = null, deletion_confirmed_at = null
     where id = p_recording and status = 'DELETION_PENDING';
    insert into poc.audit_logs(actor, action, resource_id, detail)
    values ('cleanup-worker', 'recording.delete_failed', p_recording, jsonb_build_object('error', p_error));
    return 'RETRY';
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- Safety Shield: place a hold. Wins over any not-yet-confirmed deletion.
-- ---------------------------------------------------------------------------
create or replace function poc.place_evidence_hold(p_recording uuid, p_case uuid, p_reason text)
returns text language plpgsql as $$
declare r poc.call_recordings;
begin
  select * into r from poc.call_recordings where id = p_recording for update;
  if not found then return 'NO_RECORDING'; end if;

  insert into poc.evidence_holds(recording_id, case_id, reason) values (p_recording, p_case, p_reason);
  insert into poc.audit_logs(actor, action, resource_id, detail)
  values ('safety', 'evidence.hold_placed', p_recording, jsonb_build_object('case_id', p_case));

  if r.status in ('DELETED','FAILED') then
    return 'EVIDENCE_UNAVAILABLE';
  elsif r.status = 'DELETION_PENDING' and r.deletion_confirmed_at is not null then
    return 'EVIDENCE_MAY_BE_UNAVAILABLE';
  elsif r.status in ('REQUESTED','STARTING','RECORDING','FINALISING') then
    -- not yet uploaded: hold persists; preservation runs when upload completes
    return 'HOLD_PENDING_UPLOAD';
  elsif r.status in ('PRESERVATION_PENDING','PRESERVED') then
    return 'ALREADY_HELD';
  else
    update poc.call_recordings
       set status = 'PRESERVATION_PENDING', deletion_lease = null,
           deletion_claimed_at = null, deletion_confirmed_at = null
     where id = p_recording;
    return 'PRESERVATION_PENDING';
  end if;
end $$;

-- Mark preserved only after the evidence copy is hash-verified.
create or replace function poc.mark_preserved(p_recording uuid, p_evidence_bucket text, p_evidence_key text, p_sha256 text)
returns text language plpgsql as $$
declare r poc.call_recordings;
begin
  select * into r from poc.call_recordings where id = p_recording for update;
  if r.status <> 'PRESERVATION_PENDING' then return 'INVALID_STATE'; end if;
  if r.sha256_hex is distinct from p_sha256 then return 'HASH_MISMATCH'; end if;
  update poc.call_recordings set status = 'PRESERVED',
         evidence_bucket = p_evidence_bucket, evidence_object_key = p_evidence_key
   where id = p_recording;
  insert into poc.audit_logs(actor, action, resource_id, detail)
  values ('safety', 'evidence.preserved', p_recording, jsonb_build_object('sha256', p_sha256));
  return 'PRESERVED';
end $$;
