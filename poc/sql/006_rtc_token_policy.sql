-- =============================================================================
-- Phase 0 POC — RTC token issuance policy (D-008) and recording consent (D-011).
-- Approved 2026-12-13. The Edge Function issuing LiveKit tokens calls
-- authorize_rtc_token() first and issues a 120 s token only on 'ISSUE'.
-- =============================================================================
create schema if not exists poc;
drop table if exists poc.session_participants cascade;
drop table if exists poc.accounts cascade;

create table poc.accounts (
  user_id     uuid primary key,
  suspended   boolean not null default false
);

create table poc.session_participants (
  session_id              uuid not null references poc.sessions(id),
  user_id                 uuid not null references poc.accounts(user_id),
  role                    text not null check (role in ('customer','listener')),
  rtc_identity            text not null unique,   -- opaque, server-generated
  consent_policy_version  text,
  consented_at            timestamptz,
  consent_withdrawn_at    timestamptz,
  primary key (session_id, user_id),
  unique (session_id, role)
);

create or replace function poc.is_live_state(s poc.session_state) returns boolean language sql immutable as $$
  select s in ('CONSENT_PENDING','READY','CONNECTING','ACTIVE','RECONNECTING','RECORDING_PAUSED')
$$;

-- One active session per participant (DB-enforced, not just checked).
create or replace function poc.trg_one_live_session() returns trigger language plpgsql as $$
begin
  if exists (select 1 from poc.session_participants p join poc.sessions s on s.id = p.session_id
              where p.user_id = new.user_id and p.session_id <> new.session_id and poc.is_live_state(s.state)) then
    raise exception 'CONFLICTING_ACTIVE_SESSION' using errcode = 'P0001';
  end if;
  return new;
end $$;
create trigger one_live_session before insert on poc.session_participants
  for each row execute function poc.trg_one_live_session();

-- Consent is session-specific, explicit (never preselected) and versioned. When both are
-- present the session moves CONSENT_PENDING -> READY.
create or replace function poc.give_consent(p_session uuid, p_user uuid, p_policy_version text) returns text language plpgsql as $$
declare s poc.sessions;
begin
  select * into s from poc.sessions where id = p_session for update;
  if s.state <> 'CONSENT_PENDING' then return 'INVALID_STATE'; end if;
  update poc.session_participants set consented_at = now(), consent_policy_version = p_policy_version
   where session_id = p_session and user_id = p_user and consent_withdrawn_at is null;
  if not found then return 'NOT_A_PARTICIPANT'; end if;
  if (select count(*) from poc.session_participants where session_id = p_session and consented_at is not null
        and consent_withdrawn_at is null and consent_policy_version = p_policy_version) = 2 then
    update poc.sessions set state = 'READY', state_version = state_version + 1 where id = p_session;
    return 'READY';
  end if;
  return 'WAITING_FOR_OTHER';
end $$;

-- Decline before start: cancel without charge (caller releases admission, restores trial, refunds).
create or replace function poc.decline_consent(p_session uuid, p_user uuid) returns text language plpgsql as $$
begin
  update poc.sessions set state = 'CANCELLED', state_version = state_version + 1, termination_reason = 'CONSENT_DECLINED'
   where id = p_session and state in ('CONSENT_PENDING','READY')
     and exists (select 1 from poc.session_participants where session_id = p_session and user_id = p_user);
  return case when found then 'CANCELLED_NO_CHARGE' else 'INVALID_STATE' end;
end $$;

-- Withdrawal during a call ends the conversation (accrual stops at request time; DeleteRoom
-- also stops Egress). Existing recordings follow normal retention / any lawful hold.
create or replace function poc.withdraw_consent(p_session uuid, p_user uuid) returns uuid language plpgsql as $$
begin
  update poc.session_participants set consent_withdrawn_at = now()
   where session_id = p_session and user_id = p_user and consent_withdrawn_at is null;
  if not found then return null; end if;
  return poc.request_termination(p_session, 'CONSENT_WITHDRAWN');
end $$;

create or replace function poc.authorize_rtc_token(p_session uuid, p_user uuid, p_policy_version text,
                                                   out decision text, out rtc_identity text)
language plpgsql stable as $$
declare s poc.sessions; p poc.session_participants; a poc.accounts;
begin
  select * into s from poc.sessions where id = p_session;
  select * into p from poc.session_participants where session_id = p_session and user_id = p_user;
  select * into a from poc.accounts where user_id = p_user;
  decision := case
    when a.user_id is null then 'UNAUTHENTICATED'
    when a.suspended then 'ACCOUNT_SUSPENDED'
    when s.id is null or p.user_id is null then 'NOT_A_PARTICIPANT'
    when s.state in ('ENDING','COMPLETED','FAILED','CANCELLED','EXPIRED') or s.termination_requested_at is not null then 'SESSION_TERMINATED'
    when s.state = 'CONSENT_PENDING' then 'CONSENT_REQUIRED'
    when exists (select 1 from poc.session_participants q where q.session_id = p_session
                  and (q.consented_at is null or q.consent_withdrawn_at is not null or q.consent_policy_version is distinct from p_policy_version))
      then 'CONSENT_INVALID'
    when exists (select 1 from poc.session_participants q join poc.sessions o on o.id = q.session_id
                  where q.user_id = p_user and q.session_id <> p_session and poc.is_live_state(o.state)) then 'CONFLICTING_ACTIVE_SESSION'
    when s.state not in ('READY','CONNECTING','ACTIVE','RECONNECTING','RECORDING_PAUSED') then 'NOT_ELIGIBLE'
    else 'ISSUE' end;
  rtc_identity := case when decision = 'ISSUE' then p.rtc_identity end;
end $$;
