-- =============================================================================
-- Phase 0 POC — financial rounding (D-012), infrastructure budget guards (D-015),
-- staffed operating hours (D-018) and controlled pilot limits (D-019).
-- Approved 2026-12-13. Feasibility probe; superseded by Phase 1/5 migrations.
--
-- Money is integer paise (bigint); no floating point anywhere. Ledger is append-only
-- double entry; refunds are applied by reversal entries, never by mutation.
-- Admission (admit_session) is the single server-side gate a session must pass before
-- a room is created: hours, concurrency, trial limits, storage reservation and the
-- LiveKit usage ceiling. It fails closed when a required input is unknown.
-- =============================================================================
create schema if not exists poc;

drop table if exists poc.ledger_entries cascade;
drop table if exists poc.ledger_transactions cascade;
drop table if exists poc.session_admissions cascade;
drop table if exists poc.storage_reservations cascade;
drop table if exists poc.pilot_settings cascade;
drop table if exists poc.pilot_settings_audit cascade;

-- ---------------------------------------------------------------------------
-- D-012 rounding: round half up, remainder to platform.
-- ---------------------------------------------------------------------------
create or replace function poc.listener_payout_paise(p_eligible bigint) returns bigint
language sql immutable strict as $$
  select case when p_eligible < 0 then null::bigint  -- caller error; see check below
              else (p_eligible * 65 + 50) / 100 end    -- integer division == floor for non-negative
$$;
create or replace function poc.split_paise(p_eligible bigint, out listener_paise bigint, out platform_paise bigint)
language plpgsql immutable strict as $$
begin
  if p_eligible < 0 then raise exception 'NEGATIVE_AMOUNT' using errcode = 'P0001'; end if;
  listener_paise := poc.listener_payout_paise(p_eligible);
  platform_paise := p_eligible - listener_paise;
end $$;
create or replace function poc.trial_payout_paise() returns bigint language sql immutable as 'select 800::bigint';

-- ---------------------------------------------------------------------------
-- Append-only, balanced double-entry ledger (minimal POC shape).
-- ---------------------------------------------------------------------------
create table poc.ledger_transactions (
  id               uuid primary key default gen_random_uuid(),
  idempotency_key  text not null unique,
  kind             text not null,        -- EARNING_RECOGNISED | EARNING_REVERSED | ...
  session_id       uuid,
  reverses         uuid references poc.ledger_transactions(id),
  created_at       timestamptz not null default now()
);
create table poc.ledger_entries (
  id           bigserial primary key,
  txn_id       uuid not null references poc.ledger_transactions(id),
  account      text not null,            -- customer_payments | listener_payable | platform_revenue
  direction    char(1) not null check (direction in ('D','C')),
  amount_paise bigint not null check (amount_paise > 0)
);
create or replace function poc.ledger_immutable() returns trigger language plpgsql as $$
begin raise exception 'LEDGER_APPEND_ONLY' using errcode = 'P0001'; end $$;
create trigger ledger_entries_append_only before update or delete on poc.ledger_entries
  for each row execute function poc.ledger_immutable();
create trigger ledger_txn_append_only before update or delete on poc.ledger_transactions
  for each row execute function poc.ledger_immutable();
-- balanced per transaction, checked at commit
create or replace function poc.ledger_check_balanced() returns trigger language plpgsql as $$
declare d bigint; c bigint;
begin
  select coalesce(sum(amount_paise) filter (where direction = 'D'), 0), coalesce(sum(amount_paise) filter (where direction = 'C'), 0)
    into d, c from poc.ledger_entries where txn_id = new.txn_id;
  if d <> c then raise exception 'LEDGER_UNBALANCED: txn % D=% C=%', new.txn_id, d, c using errcode = 'P0001'; end if;
  return null;
end $$;
create constraint trigger ledger_balanced after insert on poc.ledger_entries
  deferrable initially deferred for each row execute function poc.ledger_check_balanced();

create or replace function poc.post_split(p_txn uuid, p_eligible bigint, p_reverse boolean) returns void language plpgsql as $$
declare sp record;
begin
  select * into sp from poc.split_paise(p_eligible);
  if p_eligible = 0 then return; end if;
  insert into poc.ledger_entries(txn_id, account, direction, amount_paise)
  select p_txn, a, case when p_reverse then (case d when 'D' then 'C' else 'D' end) else d end, amt
    from (values ('customer_payments', 'D', p_eligible),
                 ('listener_payable', 'C', sp.listener_paise),
                 ('platform_revenue', 'C', sp.platform_paise)) v(a, d, amt)
   where amt > 0;
end $$;

-- Recognise earnings for a delivered session. Idempotent per session (no duplicate payouts).
create or replace function poc.recognise_session_earnings(p_session uuid, p_eligible_paise bigint) returns uuid
language plpgsql as $$
declare t uuid;
begin
  insert into poc.ledger_transactions(idempotency_key, kind, session_id)
  values ('earn:' || p_session, 'EARNING_RECOGNISED', p_session)
  on conflict (idempotency_key) do nothing returning id into t;
  if t is null then select id into t from poc.ledger_transactions where idempotency_key = 'earn:' || p_session; return t; end if;
  perform poc.post_split(t, p_eligible_paise, false);
  return t;
end $$;

-- Approved service refund: reverse the original recognition in full, then recognise the
-- recalculated eligible amount. History is never mutated. Idempotent per refund id.
create or replace function poc.apply_service_refund(p_session uuid, p_refund_id uuid, p_refund_paise bigint) returns jsonb
language plpgsql as $$
declare orig poc.ledger_transactions; orig_amt bigint; new_amt bigint; rev uuid; re uuid;
begin
  if p_refund_paise <= 0 then raise exception 'REFUND_MUST_BE_POSITIVE' using errcode = 'P0001'; end if;
  -- the current recognition is the latest non-reversed EARNING_RECOGNISED for the session
  select * into orig from poc.ledger_transactions t
   where t.session_id = p_session and t.kind = 'EARNING_RECOGNISED'
     and not exists (select 1 from poc.ledger_transactions r where r.reverses = t.id)
   order by created_at desc, id limit 1 for update;
  if orig.id is null then raise exception 'NO_RECOGNISED_EARNINGS' using errcode = 'P0001'; end if;
  insert into poc.ledger_transactions(idempotency_key, kind, session_id, reverses)
  values ('refund:' || p_refund_id, 'EARNING_REVERSED', p_session, orig.id)
  on conflict (idempotency_key) do nothing returning id into rev;
  if rev is null then return jsonb_build_object('replayed', true); end if;
  select amount_paise into orig_amt from poc.ledger_entries where txn_id = orig.id and account = 'customer_payments';
  orig_amt := coalesce(orig_amt, 0);
  if p_refund_paise > orig_amt then raise exception 'REFUND_EXCEEDS_ELIGIBLE' using errcode = 'P0001'; end if;
  new_amt := orig_amt - p_refund_paise;
  perform poc.post_split(rev, orig_amt, true);
  insert into poc.ledger_transactions(idempotency_key, kind, session_id)
  values ('refund-rerecognise:' || p_refund_id, 'EARNING_RECOGNISED', p_session) returning id into re;
  perform poc.post_split(re, new_amt, false);
  return jsonb_build_object('replayed', false, 'eligible_paise', new_amt,
                            'listener_paise', poc.listener_payout_paise(new_amt),
                            'platform_paise', new_amt - poc.listener_payout_paise(new_amt));
end $$;

-- Net balance per account (credits positive).
create or replace view poc.ledger_balances as
select account, sum(case direction when 'C' then amount_paise else -amount_paise end) as balance_paise
  from poc.ledger_entries group by account;

-- ---------------------------------------------------------------------------
-- D-019 pilot settings: changeable only by authorised roles; every change audited.
-- (Production: role comes from role_assignments, never user metadata.)
-- ---------------------------------------------------------------------------
create table poc.pilot_settings (
  key         text primary key,
  value       bigint,             -- null = unknown / not configured (fail closed where required)
  updated_at  timestamptz not null default now()
);
create table poc.pilot_settings_audit (
  id          bigserial primary key,
  key         text not null,
  old_value   bigint,
  new_value   bigint,
  actor_id    uuid not null,
  actor_role  text not null,
  outcome     text not null,
  created_at  timestamptz not null default now()
);
insert into poc.pilot_settings(key, value) values
  ('max_invited_customers', 100),
  ('max_approved_listeners', 10),
  ('max_simultaneous_calls', 5),
  ('max_new_trials_per_day', 20),
  ('max_trials_per_customer', 2),
  ('service_open_minute_ist', 600),     -- 10:00 IST
  ('service_close_minute_ist', 1320),   -- 22:00 IST
  ('r2_warning_bytes', 7000000000),
  ('r2_critical_bytes', 8000000000),
  ('r2_stop_bytes', 9000000000),
  ('r2_other_usage_bytes', null),       -- account-level usage outside these tables: must be measured
  ('recording_reserve_bytes_per_second', 5000),  -- measured 32 kbps stereo ≈ 4,139 B/s (14.9 MB/h)
  ('recording_reserve_overhead_bytes', 1000000),
  ('livekit_monthly_allowance_minutes', null),   -- unverified vendor allowance: fail closed
  ('livekit_used_minutes_this_month', 0);

create or replace function poc.setting(p_key text) returns bigint language sql stable as $$
  select value from poc.pilot_settings where key = p_key $$;

create or replace function poc.set_pilot_setting(p_actor uuid, p_role text, p_key text, p_value bigint) returns text
language plpgsql as $$
declare old bigint; res text;
begin
  select value into old from poc.pilot_settings where key = p_key for update;
  res := case when p_role not in ('founder','super_admin') then 'NOT_AUTHORISED'
              when not found then 'UNKNOWN_SETTING'
              when p_value is not null and p_value < 0 then 'INVALID_VALUE'
              else 'UPDATED' end;
  if res = 'UPDATED' then
    update poc.pilot_settings set value = p_value, updated_at = now() where key = p_key;
  end if;
  insert into poc.pilot_settings_audit(key, old_value, new_value, actor_id, actor_role, outcome)
  values (p_key, old, p_value, p_actor, p_role, res);
  return res;
end $$;

-- ---------------------------------------------------------------------------
-- D-015 storage: projected usage counts everything that occupies or will occupy R2.
-- Units: decimal bytes (1 GB = 10^9 B), conservative versus GiB.
-- ---------------------------------------------------------------------------
create table poc.storage_reservations (
  session_id      uuid primary key,
  reserved_bytes  bigint not null check (reserved_bytes > 0),
  status          text not null default 'RESERVED' check (status in ('RESERVED','CONSUMED','RELEASED')),
  created_at      timestamptz not null default now()
);

create or replace function poc.projected_r2_bytes() returns table(
  stored_recordings bigint, evidence_copies bigint, failed_cleanup bigint, reservations bigint,
  other_usage bigint, projected bigint, other_usage_known boolean)
language sql stable as $$
  with r as (
    select
      coalesce(sum(size_bytes) filter (where status in ('UPLOADED','VERIFIED','PRESERVATION_PENDING','PRESERVED','DELETION_CLAIMED')), 0) as stored,
      coalesce(sum(evidence_size_bytes) filter (where evidence_object_key is not null), 0) as evidence,
      coalesce(sum(size_bytes) filter (where status = 'DELETION_COMMITTED'), 0) as failed
    from poc.call_recordings
  ), res as (
    select coalesce(sum(reserved_bytes) filter (where status = 'RESERVED'), 0) as reserved from poc.storage_reservations
  )
  select r.stored, r.evidence, r.failed, res.reserved,
         coalesce(poc.setting('r2_other_usage_bytes'), 0),
         r.stored + r.evidence + r.failed + res.reserved + coalesce(poc.setting('r2_other_usage_bytes'), 0),
         poc.setting('r2_other_usage_bytes') is not null
    from r, res
$$;

create or replace function poc.r2_status() returns text language sql stable as $$
  select case when not p.other_usage_known then 'UNKNOWN_OTHER_USAGE'
              when p.projected >= poc.setting('r2_stop_bytes') then 'STOP'
              when p.projected >= poc.setting('r2_critical_bytes') then 'CRITICAL'
              when p.projected >= poc.setting('r2_warning_bytes') then 'WARNING'
              else 'OK' end
    from poc.projected_r2_bytes() p
$$;

-- Upload completes: the reservation is replaced by the real object size.
create or replace function poc.consume_storage_reservation(p_session uuid) returns void language sql as $$
  update poc.storage_reservations set status = 'CONSUMED' where session_id = p_session and status = 'RESERVED'
$$;

-- (session_admissions is declared before the LiveKit projection that reads it)
create table if not exists poc.session_admissions (
  session_id     uuid primary key,
  customer_id    uuid not null,
  is_trial       boolean not null,
  allowed_seconds int not null check (allowed_seconds > 0),
  admitted_at    timestamptz not null,
  must_end_by    timestamptz not null,
  status         text not null default 'ACTIVE' check (status in ('ACTIVE','DONE','CANCELLED_RESTORED'))
);

-- ---------------------------------------------------------------------------
-- D-015 LiveKit usage: minutes of participant connection + Egress, against the founder-
-- entered VERIFIED plan allowance. Unknown allowance => refuse new sessions.
-- ---------------------------------------------------------------------------
-- Projected = used this month + minutes reserved by sessions still ACTIVE + this session.
create or replace function poc.livekit_projected_minutes(p_additional_minutes bigint default 0) returns bigint language sql stable as $$
  select poc.setting('livekit_used_minutes_this_month')
       + coalesce((select sum(ceil(allowed_seconds * 3 / 60.0))::bigint from poc.session_admissions where status = 'ACTIVE'), 0)
       + p_additional_minutes
$$;
create or replace function poc.livekit_status(p_additional_minutes bigint default 0) returns text language sql stable as $$
  select case when poc.setting('livekit_monthly_allowance_minutes') is null then 'ALLOWANCE_UNKNOWN'
              when poc.livekit_projected_minutes(p_additional_minutes) * 100 >= poc.setting('livekit_monthly_allowance_minutes') * 95 then 'STOP'
              when poc.livekit_projected_minutes(0) * 100 >= poc.setting('livekit_monthly_allowance_minutes') * 85 then 'ESCALATE'
              when poc.livekit_projected_minutes(0) * 100 >= poc.setting('livekit_monthly_allowance_minutes') * 70 then 'WARNING'
              else 'OK' end
$$;

-- ---------------------------------------------------------------------------
-- Admission gate (D-015, D-018, D-019). Serialised with an advisory lock so concurrent
-- admissions cannot jointly exceed a limit. p_now is injectable for tests only.
-- ---------------------------------------------------------------------------
create or replace function poc.admit_session(p_session uuid, p_customer uuid, p_is_trial boolean, p_allowed_seconds int,
                                             p_now timestamptz default now()) returns text
language plpgsql as $$
declare
  ist timestamp := p_now at time zone 'Asia/Kolkata';
  minute_of_day int := extract(hour from ist)::int * 60 + extract(minute from ist)::int;
  -- worst case: allowed time + 120 s total reconnect grace + 15 s recording recovery + 60 s setup
  ends_by timestamptz := p_now + make_interval(secs => p_allowed_seconds + 120 + 15 + 60);
  close_at timestamptz := (date_trunc('day', ist) + make_interval(mins => poc.setting('service_close_minute_ist')::int)) at time zone 'Asia/Kolkata';
  need bigint := p_allowed_seconds * poc.setting('recording_reserve_bytes_per_second') + poc.setting('recording_reserve_overhead_bytes');
  proj record;
  -- assume both participants + Egress for the full allowed time
  lk_minutes bigint := ceil(p_allowed_seconds * 3 / 60.0)::bigint;
begin
  perform pg_advisory_xact_lock(hashtext('poc.admit_session'));
  if exists (select 1 from poc.session_admissions where session_id = p_session) then return 'ALREADY_ADMITTED'; end if;

  if minute_of_day < poc.setting('service_open_minute_ist') or ends_by > close_at then return 'OUTSIDE_STAFFED_HOURS'; end if;
  if (select count(*) from poc.session_admissions where status = 'ACTIVE') >= poc.setting('max_simultaneous_calls') then return 'CAPACITY_FULL'; end if;
  if p_is_trial then
    if (select count(*) from poc.session_admissions where is_trial and status <> 'CANCELLED_RESTORED'
          and (admitted_at at time zone 'Asia/Kolkata')::date = ist::date) >= poc.setting('max_new_trials_per_day') then
      return 'TRIAL_DAILY_LIMIT';
    end if;
    if (select count(*) from poc.session_admissions where is_trial and customer_id = p_customer and status <> 'CANCELLED_RESTORED')
         >= poc.setting('max_trials_per_customer') then
      return 'TRIAL_CUSTOMER_LIMIT';
    end if;
  end if;
  if poc.livekit_status(lk_minutes) in ('ALLOWANCE_UNKNOWN','STOP') then return 'RTC_BUDGET_' || poc.livekit_status(lk_minutes); end if;
  select * into proj from poc.projected_r2_bytes();
  if not proj.other_usage_known then return 'STORAGE_USAGE_UNKNOWN'; end if;
  if proj.projected + need >= poc.setting('r2_stop_bytes') then return 'STORAGE_BUDGET_STOP'; end if;

  insert into poc.storage_reservations(session_id, reserved_bytes) values (p_session, need);
  insert into poc.session_admissions(session_id, customer_id, is_trial, allowed_seconds, admitted_at, must_end_by)
  values (p_session, p_customer, p_is_trial, p_allowed_seconds, p_now, ends_by);
  return 'ADMITTED';
end $$;

-- Session never started (consent declined, recording not ready in 15 s): release capacity
-- and storage, and restore the trial (D-009, D-011).
create or replace function poc.release_admission(p_session uuid, p_restore_trial boolean) returns void language sql as $$
  update poc.session_admissions set status = case when p_restore_trial then 'CANCELLED_RESTORED' else 'DONE' end
   where session_id = p_session and status = 'ACTIVE';
  update poc.storage_reservations set status = 'RELEASED' where session_id = p_session and status = 'RESERVED';
$$;
