-- Grants SUPER_ADMIN to an existing, verified account. Run by the founder with the database
-- owner connection (never through the API, never from a client):
--   psql "$DB_URL" -v email='founder@example.com' -f scripts/bootstrap-super-admin.sql
-- The account must already exist (registered and email-verified). The person must then enrol a
-- TOTP factor in the admin app before any admin function will work (aal2 is required).
\set ON_ERROR_STOP on
select set_config('bootstrap.email', :'email', false) \g /dev/null
begin;
do $$
declare v uuid;
begin
  select u.id into v from auth.users u join public.profiles p on p.id = u.id
   where lower(u.email) = lower(current_setting('bootstrap.email'))
     and u.email_confirmed_at is not null and p.status = 'ACTIVE';
  if v is null then
    raise exception 'No active, verified account with that email';
  end if;
  insert into public.role_assignments (user_id, role, reason)
  values (v, 'SUPER_ADMIN', 'bootstrap script')
  on conflict (user_id, role) where revoked_at is null do nothing;
  insert into public.audit_logs (actor_id, action, resource_type, resource_id, details)
  values (null, 'role.bootstrap_granted', 'profile', v::text, '{"role":"SUPER_ADMIN"}');
end $$;
commit;
