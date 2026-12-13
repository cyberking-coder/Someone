-- someone. — Phase 1 foundation schema.
-- Accounts, server-controlled roles, policy versions and acceptance, feature flags (emergency
-- switches), audit log, first-party analytics, account deletion requests, idempotency and rate
-- limiting. PRD §7, §8, §18, §19, §20.2, §21.5 as amended by FOUNDER_DECISIONS_V2.
--
-- Security model:
--   * Every table has RLS enabled and starts default-deny. No table is granted to anon or
--     authenticated unless listed explicitly below; config sets auto_expose_new_tables=false.
--   * Roles come only from public.role_assignments, which clients can never write. User metadata
--     (raw_user_meta_data / app_metadata) is never consulted for authorisation.
--   * Administrative actions require an admin role AND an MFA-verified session (JWT aal = aal2).
--   * Internal helpers live in schema `private`, which the API does not expose.

-- ---------------------------------------------------------------------------------------------
-- 0. Schemas and default privileges
-- ---------------------------------------------------------------------------------------------
create schema if not exists private;
revoke all on schema private from public, anon, authenticated;
grant usage on schema private to service_role;

-- Functions are executable by PUBLIC by default. Remove that for everything created from now on
-- by this role; each callable function is granted explicitly.
alter default privileges in schema public revoke execute on functions from public;
alter default privileges in schema public revoke execute on functions from anon, authenticated;
alter default privileges in schema private revoke execute on functions from public;

-- ---------------------------------------------------------------------------------------------
-- 1. Types
-- ---------------------------------------------------------------------------------------------
create type public.app_role as enum (
  'CUSTOMER', 'LISTENER',
  'SUPER_ADMIN', 'OPERATIONS', 'QUALITY', 'SAFETY', 'FINANCE', 'SUPPORT'
);
create type public.account_status as enum ('ACTIVE', 'SUSPENDED', 'DELETION_PENDING', 'DELETED');
create type public.policy_type as enum ('TERMS', 'PRIVACY', 'RECORDING_CONSENT', 'LISTENER_AGREEMENT');
create type public.deletion_request_status as enum ('REQUESTED', 'IN_PROGRESS', 'COMPLETED', 'CANCELLED');

-- ---------------------------------------------------------------------------------------------
-- 2. Tables
-- ---------------------------------------------------------------------------------------------
create table public.policy_versions (
  id            uuid primary key default gen_random_uuid(),
  policy_type   public.policy_type not null,
  version       text not null check (version ~ '^[A-Za-z0-9._-]{1,40}$'),
  content_hash  text not null check (content_hash ~ '^[0-9a-f]{64}$'),
  -- Draft policies are placeholders for founder + qualified legal review (PRD §24). They may be
  -- accepted in local/dev environments only; production configuration must not contain drafts.
  is_draft      boolean not null default true,
  effective_at  timestamptz not null,
  created_at    timestamptz not null default now(),
  unique (policy_type, version)
);

create table public.profiles (
  id                  uuid primary key references auth.users (id) on delete cascade,
  display_name        text not null check (char_length(btrim(display_name)) between 1 and 40
                                           and display_name !~ '[\x00-\x1f\x7f<>]'),
  -- Restricted: no client column grant. Read only through private functions / service role.
  date_of_birth       date not null check (date_of_birth >= date '1900-01-01'),
  locale              text not null default 'en-IN' check (locale in ('en-IN')),
  preferred_language  text not null check (preferred_language in ('en', 'hi', 'hinglish')),
  status              public.account_status not null default 'ACTIVE',
  status_reason       text check (char_length(status_reason) <= 500),
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now()
);

create table public.role_assignments (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references public.profiles (id) on delete cascade,
  role        public.app_role not null,
  granted_by  uuid references public.profiles (id),  -- null = system (signup / bootstrap script)
  granted_at  timestamptz not null default now(),
  revoked_at  timestamptz,
  revoked_by  uuid references public.profiles (id),
  reason      text check (char_length(reason) <= 500),
  check (revoked_at is null or revoked_at >= granted_at),
  check (granted_by is null or granted_by <> user_id)   -- nobody grants themselves a role
);
create unique index role_assignments_one_active
  on public.role_assignments (user_id, role) where revoked_at is null;

create table public.policy_acceptances (
  id                 uuid primary key default gen_random_uuid(),
  user_id            uuid not null references public.profiles (id) on delete cascade,
  policy_version_id  uuid not null references public.policy_versions (id),
  accepted_at        timestamptz not null default now(),
  unique (user_id, policy_version_id)
);

create table public.feature_flags (
  key         text primary key check (key in (
                'registration', 'free_trials', 'instant_matching', 'scheduled_bookings',
                'paid_checkout', 'new_audio_sessions', 'new_recordings', 'settlements',
                'maintenance_mode')),
  enabled     boolean not null,
  updated_by  uuid references public.profiles (id),
  updated_at  timestamptz not null default now()
);

create table public.audit_logs (
  id             uuid primary key default gen_random_uuid(),
  actor_id       uuid,                -- null = system
  action         text not null check (action ~ '^[a-z][a-z0-9_.]{2,63}$'),
  resource_type  text not null check (resource_type ~ '^[a-z][a-z0-9_]{1,63}$'),
  resource_id    text,
  request_id     uuid,
  -- Never store secrets, tokens, conversation content or raw PII here.
  details        jsonb not null default '{}'::jsonb,
  created_at     timestamptz not null default now()
);
create index audit_logs_created_at on public.audit_logs (created_at desc);
create index audit_logs_resource on public.audit_logs (resource_type, resource_id);

create table public.analytics_events (
  id                    uuid primary key default gen_random_uuid(),
  pseudonymous_user_id  text check (pseudonymous_user_id ~ '^[0-9a-f]{64}$'),
  event_name            text not null,
  allowed_properties    jsonb not null default '{}'::jsonb,
  created_at            timestamptz not null default now()
);

create table public.account_deletion_requests (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid not null references public.profiles (id) on delete cascade,
  status        public.deletion_request_status not null default 'REQUESTED',
  requested_at  timestamptz not null default now(),
  completed_at  timestamptz,
  cancelled_at  timestamptz,
  check ((status = 'COMPLETED') = (completed_at is not null)),
  check ((status = 'CANCELLED') = (cancelled_at is not null))
);
create unique index account_deletion_one_open
  on public.account_deletion_requests (user_id) where status in ('REQUESTED', 'IN_PROGRESS');

-- Internal, not exposed through the API.
create table private.settings (
  key    text primary key,
  value  text not null
);
-- Salt for pseudonymous analytics IDs. Generated per database, never exported.
insert into private.settings (key, value)
values ('analytics_salt', encode(extensions.gen_random_bytes(32), 'hex'));

create table private.idempotency_keys (
  scope          text not null check (scope ~ '^[a-z][a-z0-9_-]{1,63}$'),
  subject        text not null,       -- user id, or a hash for unauthenticated callers
  key            text not null check (key ~ '^[A-Za-z0-9_-]{16,128}$'),
  request_hash   text not null check (request_hash ~ '^[0-9a-f]{64}$'),
  status         text not null check (status in ('IN_PROGRESS', 'COMPLETED')),
  response       jsonb,
  http_status    int,
  locked_until   timestamptz not null,
  created_at     timestamptz not null default now(),
  expires_at     timestamptz not null,
  primary key (scope, subject, key)
);

create table private.rate_limit_counters (
  bucket        text not null,
  subject_hash  text not null check (subject_hash ~ '^[0-9a-f]{64}$'),
  window_start  timestamptz not null,
  hits          int not null check (hits >= 0),
  primary key (bucket, subject_hash, window_start)
);

-- ---------------------------------------------------------------------------------------------
-- 3. Append-only and timestamp triggers
-- ---------------------------------------------------------------------------------------------
create function private.forbid_mutation() returns trigger
language plpgsql as $$
begin
  raise exception 'APPEND_ONLY: % is append-only', tg_table_name using errcode = 'P0001';
end $$;

create trigger audit_logs_append_only before update or delete on public.audit_logs
  for each row execute function private.forbid_mutation();
create trigger policy_acceptances_append_only before update or delete on public.policy_acceptances
  for each row execute function private.forbid_mutation();
create trigger analytics_events_append_only before update on public.analytics_events
  for each row execute function private.forbid_mutation();
-- Policy texts are immutable once published: publish a new version instead.
create trigger policy_versions_immutable before update or delete on public.policy_versions
  for each row execute function private.forbid_mutation();

-- Role history is kept: only the revocation columns may change, once.
create function private.role_assignment_guard() returns trigger
language plpgsql as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'APPEND_ONLY: revoke role assignments instead of deleting them';
  end if;
  if old.revoked_at is not null
     or new.user_id <> old.user_id or new.role <> old.role
     or new.granted_by is distinct from old.granted_by or new.granted_at <> old.granted_at then
    raise exception 'APPEND_ONLY: role assignments can only be revoked once';
  end if;
  return new;
end $$;
create trigger role_assignments_guard before update or delete on public.role_assignments
  for each row execute function private.role_assignment_guard();

create function private.touch_updated_at() returns trigger
language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end $$;
create trigger profiles_touch before update on public.profiles
  for each row execute function private.touch_updated_at();

-- ---------------------------------------------------------------------------------------------
-- 4. Identity helpers (security definer, fixed search_path)
-- ---------------------------------------------------------------------------------------------
create function private.jwt_aal() returns text
language sql stable as $$
  select coalesce(nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'aal', 'aal1')
$$;

create function private.has_role(p_user uuid, p_role public.app_role) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.role_assignments
     where user_id = p_user and role = p_role and revoked_at is null)
$$;

create function private.is_active(p_user uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.profiles where id = p_user and status = 'ACTIVE')
$$;

-- Admin check: active account, one of the roles (SUPER_ADMIN always qualifies) and an MFA
-- verified session. Used by RLS and by every admin function.
create function private.is_admin(p_roles public.app_role[] default null) returns boolean
language sql stable security definer set search_path = '' as $$
  select auth.uid() is not null
     and private.jwt_aal() = 'aal2'
     and private.is_active(auth.uid())
     and exists (
       select 1 from public.role_assignments
        where user_id = auth.uid() and revoked_at is null
          and (role = 'SUPER_ADMIN'
               or (p_roles is null and role in ('OPERATIONS','QUALITY','SAFETY','FINANCE','SUPPORT'))
               or role = any (p_roles)))
$$;

create function private.require_active_caller() returns uuid
language plpgsql stable security definer set search_path = '' as $$
declare v uuid := auth.uid();
begin
  if v is null then
    raise exception 'UNAUTHENTICATED' using errcode = 'P0001';
  end if;
  if not private.is_active(v) then
    raise exception 'ACCOUNT_RESTRICTED' using errcode = 'P0001';
  end if;
  return v;
end $$;

create function private.require_admin(p_roles public.app_role[]) returns uuid
language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.require_active_caller();
  if private.jwt_aal() <> 'aal2' then
    raise exception 'MFA_REQUIRED' using errcode = 'P0001';
  end if;
  if not private.is_admin(p_roles) then
    raise exception 'FORBIDDEN' using errcode = 'P0001';
  end if;
  return auth.uid();
end $$;

create function private.flag(p_key text) returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce((select enabled from public.feature_flags where key = p_key), false)
$$;

create function private.audit(p_actor uuid, p_action text, p_type text, p_id text,
                               p_request uuid, p_details jsonb default '{}'::jsonb)
returns void language sql security definer set search_path = '' as $$
  insert into public.audit_logs (actor_id, action, resource_type, resource_id, request_id, details)
  values (p_actor, p_action, p_type, p_id, p_request, coalesce(p_details, '{}'::jsonb))
$$;

-- Age in completed years on today's date in India (UTC stored, Asia/Kolkata for the calendar day).
create function private.age_years(p_dob date, p_now timestamptz default now()) returns int
language sql immutable as $$
  select extract(year from age((p_now at time zone 'Asia/Kolkata')::date, p_dob))::int
$$;

-- Policy versions a new account must accept: the latest effective TERMS and PRIVACY versions.
create function private.required_policy_ids(p_now timestamptz default now()) returns uuid[]
language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(id order by policy_type), '{}')
    from (select distinct on (policy_type) id, policy_type
            from public.policy_versions
           where policy_type in ('TERMS', 'PRIVACY') and effective_at <= p_now
           order by policy_type, effective_at desc, created_at desc) t
$$;

-- ---------------------------------------------------------------------------------------------
-- 5. Signup: server-side validation of registration data (PRD §8.3)
-- ---------------------------------------------------------------------------------------------
-- Runs inside GoTrue's insert into auth.users. Raising aborts the signup, so an underage or
-- incomplete registration never creates an account, whichever client called the Auth API.
create function private.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  m          jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
  v_dob      date;
  v_required uuid[];
  v_accepted uuid[];
begin
  if not private.flag('registration') or private.flag('maintenance_mode') then
    raise exception 'REGISTRATION_CLOSED' using errcode = 'P0001';
  end if;

  begin
    v_dob := (m ->> 'date_of_birth')::date;
  exception when others then
    raise exception 'INVALID_DATE_OF_BIRTH' using errcode = 'P0001';
  end;
  if v_dob is null or v_dob < date '1900-01-01' or v_dob > (now() at time zone 'Asia/Kolkata')::date then
    raise exception 'INVALID_DATE_OF_BIRTH' using errcode = 'P0001';
  end if;
  if private.age_years(v_dob) < 18 then
    raise exception 'UNDERAGE' using errcode = 'P0001';
  end if;

  v_required := private.required_policy_ids();
  if cardinality(v_required) < 2 then
    raise exception 'POLICIES_UNAVAILABLE' using errcode = 'P0001';
  end if;
  begin
    select coalesce(array_agg(x::uuid), '{}') into v_accepted
      from jsonb_array_elements_text(coalesce(m -> 'accepted_policy_version_ids', '[]'::jsonb)) x;
  exception when others then
    raise exception 'POLICY_ACCEPTANCE_REQUIRED' using errcode = 'P0001';
  end;
  if not (v_required <@ v_accepted) then
    raise exception 'POLICY_ACCEPTANCE_REQUIRED' using errcode = 'P0001';
  end if;

  insert into public.profiles (id, display_name, date_of_birth, preferred_language)
  values (new.id, btrim(m ->> 'display_name'), v_dob, m ->> 'preferred_language');

  insert into public.policy_acceptances (user_id, policy_version_id)
  select new.id, unnest(v_required);

  -- Every account starts as a customer. LISTENER and admin roles are granted only by an
  -- authorised administrator (PRD §7).
  insert into public.role_assignments (user_id, role, reason) values (new.id, 'CUSTOMER', 'signup');

  perform private.audit(null, 'account.registered', 'profile', new.id::text, null, '{}'::jsonb);
  return new;
exception
  when check_violation or not_null_violation then
    raise exception 'INVALID_REGISTRATION' using errcode = 'P0001';
end $$;

create trigger on_auth_user_created after insert on auth.users
  for each row execute function private.handle_new_user();

-- ---------------------------------------------------------------------------------------------
-- 6. Client-callable functions (RPC). Each one checks the caller itself.
-- ---------------------------------------------------------------------------------------------

-- What a registration form needs: whether signup is open, and the policy versions to accept.
create function public.get_registration_requirements() returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'registration_open', private.flag('registration') and not private.flag('maintenance_mode'),
    'minimum_age', 18,
    'languages', jsonb_build_array('en', 'hi', 'hinglish'),
    'policies', coalesce((
      select jsonb_agg(jsonb_build_object('id', id, 'policy_type', policy_type, 'version', version,
                                          'is_draft', is_draft, 'effective_at', effective_at)
                       order by policy_type)
        from public.policy_versions where id = any (private.required_policy_ids())), '[]'::jsonb))
$$;

-- Current account summary for routing (splash/verified state). No DOB returned.
create function public.get_my_account() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v uuid := auth.uid(); r jsonb;
begin
  if v is null then raise exception 'UNAUTHENTICATED' using errcode = 'P0001'; end if;
  select jsonb_build_object(
           'id', p.id,
           'display_name', p.display_name,
           'locale', p.locale,
           'preferred_language', p.preferred_language,
           'status', p.status,
           'email_verified', u.email_confirmed_at is not null,
           'roles', coalesce((select jsonb_agg(ra.role order by ra.role)
                                from public.role_assignments ra
                               where ra.user_id = p.id and ra.revoked_at is null), '[]'::jsonb),
           'mfa_verified', private.jwt_aal() = 'aal2',
           'deletion_requested', exists (select 1 from public.account_deletion_requests d
                                          where d.user_id = p.id and d.status in ('REQUESTED','IN_PROGRESS')))
    into r
    from public.profiles p join auth.users u on u.id = p.id
   where p.id = v;
  if r is null then raise exception 'PROFILE_NOT_FOUND' using errcode = 'P0001'; end if;
  return r;
end $$;

create function public.request_account_deletion(p_request_id uuid default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v uuid := auth.uid(); r public.account_deletion_requests;
begin
  if v is null then raise exception 'UNAUTHENTICATED' using errcode = 'P0001'; end if;
  -- Suspended accounts may still ask for deletion; deleted ones cannot.
  if not exists (select 1 from public.profiles where id = v and status in ('ACTIVE','SUSPENDED')) then
    raise exception 'ACCOUNT_RESTRICTED' using errcode = 'P0001';
  end if;
  select * into r from public.account_deletion_requests
   where user_id = v and status in ('REQUESTED','IN_PROGRESS');
  if not found then
    insert into public.account_deletion_requests (user_id) values (v) returning * into r;
    perform private.audit(v, 'account.deletion_requested', 'account_deletion_request', r.id::text, p_request_id);
  end if;
  return jsonb_build_object('id', r.id, 'status', r.status, 'requested_at', r.requested_at);
end $$;

create function public.cancel_account_deletion(p_request_id uuid default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v uuid := auth.uid(); r public.account_deletion_requests;
begin
  if v is null then raise exception 'UNAUTHENTICATED' using errcode = 'P0001'; end if;
  update public.account_deletion_requests
     set status = 'CANCELLED', cancelled_at = now()
   where user_id = v and status = 'REQUESTED'
  returning * into r;
  if not found then raise exception 'NO_CANCELLABLE_REQUEST' using errcode = 'P0001'; end if;
  perform private.audit(v, 'account.deletion_cancelled', 'account_deletion_request', r.id::text, p_request_id);
  return jsonb_build_object('id', r.id, 'status', r.status);
end $$;

-- First-party analytics: allow-listed events and properties only, pseudonymous user ID.
create function public.track_event(p_event text, p_properties jsonb default '{}'::jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare
  allowed constant jsonb := jsonb_build_object(
    'app_opened',             jsonb_build_array('platform', 'app_version'),
    'welcome_viewed',         jsonb_build_array(),
    'registration_started',   jsonb_build_array(),
    'registration_submitted', jsonb_build_array(),
    'verification_viewed',    jsonb_build_array(),
    'sign_in_succeeded',      jsonb_build_array(),
    'sign_out',               jsonb_build_array());
  keys jsonb; props jsonb := '{}'::jsonb; k text; pid text;
begin
  keys := allowed -> p_event;
  if keys is null then raise exception 'UNKNOWN_EVENT' using errcode = 'P0001'; end if;
  for k in select jsonb_array_elements_text(keys) loop
    if p_properties ? k and jsonb_typeof(p_properties -> k) = 'string'
       and char_length(p_properties ->> k) <= 40 then
      props := props || jsonb_build_object(k, p_properties ->> k);
    end if;
  end loop;
  if auth.uid() is not null then
    pid := encode(extensions.hmac(auth.uid()::text,
                  (select value from private.settings where key = 'analytics_salt'), 'sha256'), 'hex');
  end if;
  insert into public.analytics_events (pseudonymous_user_id, event_name, allowed_properties)
  values (pid, p_event, props);
end $$;

-- ---------------------------------------------------------------------------------------------
-- 7. Administrative functions (role + MFA enforced in the database)
-- ---------------------------------------------------------------------------------------------
create function public.admin_grant_role(p_user uuid, p_role public.app_role, p_reason text,
                                        p_request_id uuid default null) returns uuid
language plpgsql security definer set search_path = '' as $$
declare v_actor uuid; v_id uuid;
begin
  if p_role in ('SUPER_ADMIN','OPERATIONS','QUALITY','SAFETY','FINANCE','SUPPORT') then
    v_actor := private.require_admin(array['SUPER_ADMIN']::public.app_role[]);
  elsif p_role = 'LISTENER' then
    -- Phase 2 will additionally require an approved listener application.
    v_actor := private.require_admin(array['OPERATIONS']::public.app_role[]);
  else
    v_actor := private.require_admin(array['OPERATIONS','SUPPORT']::public.app_role[]);
  end if;
  if p_user = v_actor then
    raise exception 'SELF_GRANT_FORBIDDEN' using errcode = 'P0001';
  end if;
  if p_reason is null or char_length(btrim(p_reason)) < 3 then
    raise exception 'REASON_REQUIRED' using errcode = 'P0001';
  end if;
  if not exists (select 1 from public.profiles where id = p_user and status = 'ACTIVE') then
    raise exception 'TARGET_NOT_ACTIVE' using errcode = 'P0001';
  end if;
  insert into public.role_assignments (user_id, role, granted_by, reason)
  values (p_user, p_role, v_actor, btrim(p_reason))
  on conflict (user_id, role) where revoked_at is null do nothing
  returning id into v_id;
  if v_id is null then
    raise exception 'ROLE_ALREADY_ACTIVE' using errcode = 'P0001';
  end if;
  perform private.audit(v_actor, 'role.granted', 'profile', p_user::text, p_request_id,
                        jsonb_build_object('role', p_role));
  return v_id;
end $$;

create function public.admin_revoke_role(p_user uuid, p_role public.app_role, p_reason text,
                                         p_request_id uuid default null) returns void
language plpgsql security definer set search_path = '' as $$
declare v_actor uuid; n int;
begin
  if p_role in ('SUPER_ADMIN','OPERATIONS','QUALITY','SAFETY','FINANCE','SUPPORT') then
    v_actor := private.require_admin(array['SUPER_ADMIN']::public.app_role[]);
  else
    v_actor := private.require_admin(array['OPERATIONS']::public.app_role[]);
  end if;
  if p_reason is null or char_length(btrim(p_reason)) < 3 then
    raise exception 'REASON_REQUIRED' using errcode = 'P0001';
  end if;
  -- Keep at least one super admin.
  if p_role = 'SUPER_ADMIN' and (select count(*) from public.role_assignments
                                  where role = 'SUPER_ADMIN' and revoked_at is null) <= 1 then
    raise exception 'LAST_SUPER_ADMIN' using errcode = 'P0001';
  end if;
  update public.role_assignments
     set revoked_at = now(), revoked_by = v_actor, reason = btrim(p_reason)
   where user_id = p_user and role = p_role and revoked_at is null;
  get diagnostics n = row_count;
  if n = 0 then raise exception 'ROLE_NOT_ACTIVE' using errcode = 'P0001'; end if;
  perform private.audit(v_actor, 'role.revoked', 'profile', p_user::text, p_request_id,
                        jsonb_build_object('role', p_role));
end $$;

-- Suspend or reinstate an account. Suspension also revokes every refresh token and session so
-- the user is signed out everywhere; the remaining access token is useless because every
-- database path checks account status.
create function public.admin_set_account_status(p_user uuid, p_status public.account_status,
                                                p_reason text, p_request_id uuid default null)
returns void language plpgsql security definer set search_path = '' as $$
declare v_actor uuid; v_old public.account_status;
begin
  v_actor := private.require_admin(array['OPERATIONS','SAFETY']::public.app_role[]);
  if p_status not in ('ACTIVE','SUSPENDED') then
    raise exception 'INVALID_STATUS' using errcode = 'P0001';
  end if;
  if p_user = v_actor then raise exception 'SELF_ACTION_FORBIDDEN' using errcode = 'P0001'; end if;
  if p_reason is null or char_length(btrim(p_reason)) < 3 then
    raise exception 'REASON_REQUIRED' using errcode = 'P0001';
  end if;
  if private.has_role(p_user, 'SUPER_ADMIN') and not private.is_admin(array['SUPER_ADMIN']::public.app_role[]) then
    raise exception 'FORBIDDEN' using errcode = 'P0001';
  end if;
  select status into v_old from public.profiles where id = p_user for update;
  if not found then raise exception 'NOT_FOUND' using errcode = 'P0001'; end if;
  if v_old not in ('ACTIVE','SUSPENDED') then raise exception 'INVALID_STATUS' using errcode = 'P0001'; end if;
  update public.profiles set status = p_status, status_reason = btrim(p_reason) where id = p_user;
  if p_status = 'SUSPENDED' then
    delete from auth.sessions where user_id = p_user;   -- cascades to refresh tokens
    delete from auth.refresh_tokens where user_id = p_user::text;
  end if;
  perform private.audit(v_actor, 'account.status_changed', 'profile', p_user::text, p_request_id,
                        jsonb_build_object('from', v_old, 'to', p_status));
end $$;

create function public.admin_set_feature_flag(p_key text, p_enabled boolean, p_reason text,
                                              p_request_id uuid default null) returns void
language plpgsql security definer set search_path = '' as $$
declare v_actor uuid; v_old boolean;
begin
  v_actor := private.require_admin(array['OPERATIONS']::public.app_role[]);
  if p_reason is null or char_length(btrim(p_reason)) < 3 then
    raise exception 'REASON_REQUIRED' using errcode = 'P0001';
  end if;
  select enabled into v_old from public.feature_flags where key = p_key for update;
  if not found then raise exception 'NOT_FOUND' using errcode = 'P0001'; end if;
  -- Switches only stop new activity; they never touch entitlements or evidence (PRD §21.5).
  update public.feature_flags set enabled = p_enabled, updated_by = v_actor, updated_at = now()
   where key = p_key;
  perform private.audit(v_actor, 'feature_flag.changed', 'feature_flag', p_key, p_request_id,
                        jsonb_build_object('from', v_old, 'to', p_enabled));
end $$;

-- Admin user directory: minimum fields, no date of birth, no contact details beyond email
-- for SUPPORT/OPERATIONS (needed to locate an account).
create function public.admin_list_accounts(p_search text default null, p_limit int default 50,
                                           p_offset int default 0)
returns table (id uuid, display_name text, email text, status public.account_status,
               roles public.app_role[], created_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.require_admin(array['OPERATIONS','SUPPORT','SAFETY']::public.app_role[]);
  return query
    select p.id, p.display_name, u.email::text, p.status,
           coalesce((select array_agg(ra.role order by ra.role) from public.role_assignments ra
                      where ra.user_id = p.id and ra.revoked_at is null), '{}'),
           p.created_at
      from public.profiles p join auth.users u on u.id = p.id
     where p_search is null or p_search = ''
        or p.display_name ilike '%' || replace(replace(p_search, '%', '\%'), '_', '\_') || '%'
        or u.email ilike '%' || replace(replace(p_search, '%', '\%'), '_', '\_') || '%'
     order by p.created_at desc
     limit least(greatest(coalesce(p_limit, 50), 1), 200) offset greatest(coalesce(p_offset, 0), 0);
end $$;

-- ---------------------------------------------------------------------------------------------
-- 8. Service-role-only helpers for Edge Functions: idempotency and rate limiting
-- ---------------------------------------------------------------------------------------------
-- Begin an idempotent operation. Returns {state: 'NEW'|'REPLAY'|'IN_PROGRESS'|'MISMATCH', ...}.
create function public.idempotency_begin(p_scope text, p_subject text, p_key text,
                                         p_request_hash text, p_lock_s int default 30,
                                         p_retain_s int default 86400) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare r private.idempotency_keys;
begin
  delete from private.idempotency_keys
   where scope = p_scope and subject = p_subject and key = p_key and expires_at < now();
  insert into private.idempotency_keys (scope, subject, key, request_hash, status, locked_until, expires_at)
  values (p_scope, p_subject, p_key, p_request_hash, 'IN_PROGRESS',
          now() + make_interval(secs => p_lock_s), now() + make_interval(secs => p_retain_s))
  on conflict do nothing;
  if found then return jsonb_build_object('state', 'NEW'); end if;

  select * into r from private.idempotency_keys
   where scope = p_scope and subject = p_subject and key = p_key for update;
  if r.request_hash <> p_request_hash then
    return jsonb_build_object('state', 'MISMATCH');
  end if;
  if r.status = 'COMPLETED' then
    return jsonb_build_object('state', 'REPLAY', 'response', r.response, 'http_status', r.http_status);
  end if;
  if r.locked_until > now() then
    return jsonb_build_object('state', 'IN_PROGRESS');
  end if;
  -- Previous attempt died without completing: take over the lock.
  update private.idempotency_keys set locked_until = now() + make_interval(secs => p_lock_s)
   where scope = p_scope and subject = p_subject and key = p_key;
  return jsonb_build_object('state', 'NEW');
end $$;

create function public.idempotency_complete(p_scope text, p_subject text, p_key text,
                                            p_response jsonb, p_http_status int) returns void
language plpgsql security definer set search_path = '' as $$
begin
  update private.idempotency_keys
     set status = 'COMPLETED', response = p_response, http_status = p_http_status
   where scope = p_scope and subject = p_subject and key = p_key and status = 'IN_PROGRESS';
  if not found then raise exception 'IDEMPOTENCY_STATE' using errcode = 'P0001'; end if;
end $$;

-- Release a key whose operation failed retryably, so the client may retry with the same key.
create function public.idempotency_abandon(p_scope text, p_subject text, p_key text) returns void
language sql security definer set search_path = '' as $$
  delete from private.idempotency_keys
   where scope = p_scope and subject = p_subject and key = p_key and status = 'IN_PROGRESS'
$$;

-- Fixed-window rate limit. The subject (IP, email, user id) is hashed with a per-database salt
-- before storage, so raw identifiers are never persisted.
create function public.rate_limit_hit(p_bucket text, p_subject text, p_limit int, p_window_s int)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_hash text := encode(extensions.hmac(p_subject,
                   (select value from private.settings where key = 'analytics_salt'), 'sha256'), 'hex');
  v_window timestamptz := to_timestamp(floor(extract(epoch from now()) / p_window_s) * p_window_s);
  v_hits int;
begin
  if p_limit < 1 or p_window_s < 1 then raise exception 'INVALID_LIMIT' using errcode = 'P0001'; end if;
  insert into private.rate_limit_counters (bucket, subject_hash, window_start, hits)
  values (p_bucket, v_hash, v_window, 1)
  on conflict (bucket, subject_hash, window_start) do update set hits = private.rate_limit_counters.hits + 1
  returning hits into v_hits;
  return jsonb_build_object(
    'allowed', v_hits <= p_limit,
    'remaining', greatest(p_limit - v_hits, 0),
    'retry_after_s', case when v_hits <= p_limit then 0
                          else ceil(extract(epoch from (v_window + make_interval(secs => p_window_s) - now())))::int end);
end $$;

create function public.purge_expired_server_state() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare a int; b int;
begin
  delete from private.idempotency_keys where expires_at < now();
  get diagnostics a = row_count;
  delete from private.rate_limit_counters where window_start < now() - interval '1 day';
  get diagnostics b = row_count;
  return jsonb_build_object('idempotency', a, 'rate_limit', b);
end $$;

-- ---------------------------------------------------------------------------------------------
-- 9. Row Level Security and grants
-- ---------------------------------------------------------------------------------------------
alter table public.policy_versions           enable row level security;
alter table public.profiles                  enable row level security;
alter table public.role_assignments          enable row level security;
alter table public.policy_acceptances        enable row level security;
alter table public.feature_flags             enable row level security;
alter table public.audit_logs                enable row level security;
alter table public.analytics_events          enable row level security;
alter table public.account_deletion_requests enable row level security;
alter table private.settings                 enable row level security;
alter table private.idempotency_keys         enable row level security;
alter table private.rate_limit_counters      enable row level security;

-- Make sure nothing leaks through earlier default grants.
revoke all on all tables in schema public from anon, authenticated;
revoke all on all tables in schema private from anon, authenticated;

-- policy_versions: public reference data (needed before signup).
grant select on public.policy_versions to anon, authenticated;
create policy policy_versions_read on public.policy_versions for select to anon, authenticated
  using (effective_at <= now());

-- feature_flags: readable so clients can show "registration paused" / maintenance states.
grant select on public.feature_flags to anon, authenticated;
create policy feature_flags_read on public.feature_flags for select to anon, authenticated using (true);

-- profiles: own row only; date_of_birth and status_reason are not granted at column level.
grant select (id, display_name, locale, preferred_language, status, created_at, updated_at)
  on public.profiles to authenticated;
grant update (display_name, preferred_language) on public.profiles to authenticated;
create policy profiles_select_own on public.profiles for select to authenticated
  using (id = (select auth.uid()));
create policy profiles_update_own on public.profiles for update to authenticated
  using (id = (select auth.uid()) and status = 'ACTIVE')
  with check (id = (select auth.uid()) and status = 'ACTIVE');
-- Admins read profiles through admin_list_accounts(); no direct table access.

-- role_assignments: a user may see their own active roles; admins (MFA) may read all.
grant select on public.role_assignments to authenticated;
create policy role_assignments_select_own on public.role_assignments for select to authenticated
  using (user_id = (select auth.uid()));
create policy role_assignments_select_admin on public.role_assignments for select to authenticated
  using ((select private.is_admin(array['OPERATIONS','SUPPORT','SAFETY']::public.app_role[])));
-- No insert/update/delete grants: role changes only through admin_grant_role / admin_revoke_role.

grant select on public.policy_acceptances to authenticated;
create policy policy_acceptances_select_own on public.policy_acceptances for select to authenticated
  using (user_id = (select auth.uid()));

grant select on public.account_deletion_requests to authenticated;
create policy deletion_select_own on public.account_deletion_requests for select to authenticated
  using (user_id = (select auth.uid()));
create policy deletion_select_admin on public.account_deletion_requests for select to authenticated
  using ((select private.is_admin(array['OPERATIONS','SUPPORT']::public.app_role[])));

grant select on public.audit_logs to authenticated;
create policy audit_logs_select_admin on public.audit_logs for select to authenticated
  using ((select private.is_admin(array['SUPER_ADMIN']::public.app_role[])));

-- analytics_events: write only via track_event(); no client reads.

-- Supabase grants EXECUTE on new functions to anon/authenticated/service_role through default
-- privileges owned by another role, so the default-privilege revoke above is not enough. Revoke
-- everything explicitly, then grant function by function (verified by rls_matrix.test.sql).
revoke execute on all functions in schema public from public, anon, authenticated, service_role;
revoke execute on all functions in schema private from public, anon, authenticated, service_role;

-- Private helpers used inside RLS policies must be executable by the API roles.
grant usage on schema private to authenticated;
grant execute on function private.is_admin(public.app_role[]) to authenticated;

-- RPC grants.
grant execute on function public.get_registration_requirements() to anon, authenticated, service_role;
grant execute on function public.get_my_account() to authenticated;
grant execute on function public.request_account_deletion(uuid) to authenticated;
grant execute on function public.cancel_account_deletion(uuid) to authenticated;
grant execute on function public.track_event(text, jsonb) to anon, authenticated;
grant execute on function public.admin_grant_role(uuid, public.app_role, text, uuid) to authenticated;
grant execute on function public.admin_revoke_role(uuid, public.app_role, text, uuid) to authenticated;
grant execute on function public.admin_set_account_status(uuid, public.account_status, text, uuid) to authenticated;
grant execute on function public.admin_set_feature_flag(text, boolean, text, uuid) to authenticated;
grant execute on function public.admin_list_accounts(text, int, int) to authenticated;
grant execute on function public.idempotency_begin(text, text, text, text, int, int) to service_role;
grant execute on function public.idempotency_complete(text, text, text, jsonb, int) to service_role;
grant execute on function public.idempotency_abandon(text, text, text) to service_role;
grant execute on function public.rate_limit_hit(text, text, int, int) to service_role;
grant execute on function public.purge_expired_server_state() to service_role;

-- Feature flags: default values. Registration on; everything not built yet off.
insert into public.feature_flags (key, enabled) values
  ('registration', true), ('free_trials', false), ('instant_matching', false),
  ('scheduled_bookings', false), ('paid_checkout', false), ('new_audio_sessions', false),
  ('new_recordings', false), ('settlements', false), ('maintenance_mode', false);
