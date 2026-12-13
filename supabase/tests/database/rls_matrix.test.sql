-- RLS and privilege matrix: anonymous, customer, listener, and each admin role with and without
-- MFA (PRD §19, §27 Security). Every exposed table is covered.
begin;
\ir ../helpers/setup.psql
select plan(64);

-- Fixtures (as postgres).
create temp table ids (name text primary key, id uuid) on commit drop;
grant select on ids to anon, authenticated;
insert into ids values
  ('cust',  pg_temp.mkuser('cust@example.test')),
  ('cust2', pg_temp.mkuser('cust2@example.test')),
  ('lis',   pg_temp.mkuser('lis@example.test')),
  ('super', pg_temp.mkuser('super@example.test')),
  ('ops',   pg_temp.mkuser('ops@example.test')),
  ('qual',  pg_temp.mkuser('qual@example.test')),
  ('safe',  pg_temp.mkuser('safe@example.test')),
  ('fin',   pg_temp.mkuser('fin@example.test')),
  ('sup',   pg_temp.mkuser('sup@example.test'));
select pg_temp.grant_role((select id from ids where name='lis'),   'LISTENER');
select pg_temp.grant_role((select id from ids where name='super'), 'SUPER_ADMIN');
select pg_temp.grant_role((select id from ids where name='ops'),   'OPERATIONS');
select pg_temp.grant_role((select id from ids where name='qual'),  'QUALITY');
select pg_temp.grant_role((select id from ids where name='safe'),  'SAFETY');
select pg_temp.grant_role((select id from ids where name='fin'),   'FINANCE');
select pg_temp.grant_role((select id from ids where name='sup'),   'SUPPORT');
insert into public.account_deletion_requests (user_id) values ((select id from ids where name='cust2'));
insert into public.analytics_events (event_name) values ('app_opened');

-- RLS is enabled on every table in the exposed schema, and on private tables.
select is((select count(*)::int from pg_tables where schemaname in ('public','private') and not rowsecurity),
          0, 'RLS enabled on every public and private table');

-- Exact allow-list of callable functions per API role (guards against default-privilege leaks).
select set_eq($$ select p.proname::text from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                 where n.nspname in ('public','private') and has_function_privilege('anon', p.oid, 'execute') $$,
              array['get_registration_requirements','track_event'],
              'anon can execute exactly the allow-listed functions');
select set_eq($$ select p.proname::text from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                 where n.nspname in ('public','private') and has_function_privilege('authenticated', p.oid, 'execute') $$,
              array['get_registration_requirements','track_event','get_my_account','request_account_deletion',
                    'cancel_account_deletion','admin_grant_role','admin_revoke_role','admin_set_account_status',
                    'admin_set_feature_flag','admin_list_accounts','is_admin'],
              'authenticated can execute exactly the allow-listed functions');

-- ============================== anonymous ==============================
select pg_temp.as_anon();
select throws_ok('select * from public.profiles', '42501', null, 'anon: profiles denied');
select throws_ok('select * from public.role_assignments', '42501', null, 'anon: role_assignments denied');
select throws_ok('select * from public.audit_logs', '42501', null, 'anon: audit_logs denied');
select throws_ok('select * from public.analytics_events', '42501', null, 'anon: analytics_events denied');
select throws_ok('select * from public.account_deletion_requests', '42501', null, 'anon: deletion requests denied');
select throws_ok('select * from public.policy_acceptances', '42501', null, 'anon: acceptances denied');
select throws_ok('select * from private.settings', '42501', null, 'anon: private schema denied');
select ok((select count(*) from public.policy_versions) >= 2, 'anon: can read effective policy versions');
select is((select count(*)::int from public.feature_flags), 9, 'anon: can read feature flags');
select throws_ok($$ update public.feature_flags set enabled = true $$, '42501', null, 'anon: cannot change flags');
select throws_ok($$ select public.get_my_account() $$, '42501', null, 'anon: get_my_account not executable');
select throws_ok($$ select public.rate_limit_hit('x','y',1,1) $$, '42501', null, 'anon: rate limiter is service-only');
reset role;

-- ============================== customer ==============================
select pg_temp.as_user((select id from ids where name='cust'));
select is((select count(*)::int from public.profiles), 1, 'customer: sees only own profile');
select is((select id from public.profiles), (select id from ids where name='cust'), 'customer: the row is theirs');
select throws_ok('select date_of_birth from public.profiles', '42501', null, 'customer: date_of_birth column denied');
select throws_ok('select status_reason from public.profiles', '42501', null, 'customer: status_reason column denied');
select lives_ok($$ update public.profiles set display_name = 'Renamed' $$, 'customer: can rename self');
select throws_ok($$ update public.profiles set status = 'ACTIVE' $$, '42501', null, 'customer: cannot change own status');
select throws_ok($$ update public.profiles set date_of_birth = '1980-01-01' $$, '42501', null, 'customer: cannot change DOB');
select is((select count(*)::int from public.role_assignments), 1, 'customer: sees only own role');
select throws_ok(format($$ insert into public.role_assignments (user_id, role) values (%L, 'SUPER_ADMIN') $$,
                        (select id from ids where name='cust')), '42501', null, 'customer: cannot insert a role');
select throws_ok($$ update public.role_assignments set role = 'SUPER_ADMIN' $$, '42501', null, 'customer: cannot edit a role');
select throws_ok($$ delete from public.role_assignments $$, '42501', null, 'customer: cannot delete a role');
select is((select count(*)::int from public.audit_logs), 0, 'customer: no audit log rows');
select throws_ok($$ insert into public.audit_logs (action, resource_type) values ('x.y.z','t') $$, '42501', null,
                 'customer: cannot write audit log');
select throws_ok('select * from public.analytics_events', '42501', null, 'customer: analytics not readable');
select is((select count(*)::int from public.account_deletion_requests), 0, 'customer: cannot see others'' deletion requests');
select is((select count(*)::int from public.policy_acceptances), 2, 'customer: sees own acceptances');
select throws_ok($$ insert into public.policy_versions (policy_type, version, content_hash, effective_at)
                    values ('TERMS','evil', repeat('d',64), now()) $$, '42501', null, 'customer: cannot publish policy');
select throws_ok($$ select public.admin_grant_role((select id from ids where name='cust'), 'SUPER_ADMIN', 'self') $$,
                 'P0001', 'MFA_REQUIRED', 'customer (aal1): admin RPC refused');
reset role;
select pg_temp.as_user((select id from ids where name='cust'), 'aal2');
select throws_ok($$ select public.admin_grant_role((select id from ids where name='cust2'), 'LISTENER', 'friend') $$,
                 'P0001', 'FORBIDDEN', 'customer (aal2): cannot grant LISTENER');
select throws_ok($$ select public.admin_list_accounts() $$, 'P0001', 'FORBIDDEN', 'customer: cannot list accounts');
select throws_ok($$ select public.idempotency_begin('s','u','k','h') $$, '42501', null, 'customer: idempotency is service-only');
reset role;

-- ============================== listener ==============================
select pg_temp.as_user((select id from ids where name='lis'), 'aal2');
select is((select count(*)::int from public.profiles), 1, 'listener: sees only own profile');
select is((select count(*)::int from public.role_assignments), 2, 'listener: sees own CUSTOMER and LISTENER roles');
select throws_ok($$ select public.admin_grant_role((select id from ids where name='cust'), 'LISTENER', 'approve') $$,
                 'P0001', 'FORBIDDEN', 'listener: cannot approve listeners');
select throws_ok($$ select public.admin_set_account_status((select id from ids where name='cust'), 'SUSPENDED', 'x y z') $$,
                 'P0001', 'FORBIDDEN', 'listener: cannot suspend accounts');
reset role;

-- ============================== admin roles without MFA ==============================
select pg_temp.as_user((select id from ids where name='super'), 'aal1');
select is((select count(*)::int from public.role_assignments), 2, 'super admin (aal1): only own roles visible');
select is((select count(*)::int from public.audit_logs), 0, 'super admin (aal1): audit log hidden');
select throws_ok($$ select public.admin_list_accounts() $$, 'P0001', 'MFA_REQUIRED', 'super admin (aal1): admin RPC needs MFA');
reset role;
select pg_temp.as_user((select id from ids where name='ops'), 'aal1');
select throws_ok($$ select public.admin_set_feature_flag('free_trials', true, 'test it') $$, 'P0001', 'MFA_REQUIRED',
                 'operations (aal1): flag change needs MFA');
reset role;

-- ============================== admin roles with MFA ==============================
select pg_temp.as_user((select id from ids where name='super'), 'aal2');
select ok((select count(*) from public.role_assignments) >= 10, 'super admin (aal2): sees all roles');
select ok((select count(*) from public.audit_logs) > 0, 'super admin (aal2): reads audit log');
select throws_ok('select date_of_birth from public.profiles', '42501', null, 'super admin: DOB column still denied');
select is((select count(*)::int from public.profiles), 1, 'super admin: no direct profile table access beyond own');
select throws_ok($$ select public.admin_grant_role((select id from ids where name='super'), 'SAFETY', 'self') $$,
                 'P0001', 'SELF_GRANT_FORBIDDEN', 'super admin: cannot grant self');
reset role;

select pg_temp.as_user((select id from ids where name='ops'), 'aal2');
select ok((select count(*) from public.role_assignments) >= 10, 'operations (aal2): sees role assignments');
select is((select count(*)::int from public.audit_logs), 0, 'operations: audit log is super-admin only');
select throws_ok($$ select public.admin_grant_role((select id from ids where name='cust'), 'SUPER_ADMIN', 'promote') $$,
                 'P0001', 'FORBIDDEN', 'operations: cannot grant admin roles');
select lives_ok($$ select public.admin_grant_role((select id from ids where name='cust'), 'LISTENER', 'approved in test') $$,
                'operations: can grant LISTENER');
select is((select count(*)::int from public.account_deletion_requests), 1, 'operations: sees deletion requests');
reset role;

select pg_temp.as_user((select id from ids where name='qual'), 'aal2');
select is((select count(*)::int from public.role_assignments), 2, 'quality: no directory access, own roles only');
select throws_ok($$ select public.admin_list_accounts() $$, 'P0001', 'FORBIDDEN', 'quality: cannot list accounts');
reset role;

select pg_temp.as_user((select id from ids where name='fin'), 'aal2');
select is((select count(*)::int from public.role_assignments), 2, 'finance: own roles only');
select throws_ok($$ select public.admin_set_feature_flag('paid_checkout', true, 'turn on') $$, 'P0001', 'FORBIDDEN',
                 'finance: cannot change flags');
reset role;

select pg_temp.as_user((select id from ids where name='sup'), 'aal2');
select ok((select count(*) from public.admin_list_accounts()) >= 9, 'support: can look up accounts');
select is((select count(*)::int from public.account_deletion_requests), 1, 'support: sees deletion requests');
select throws_ok($$ select public.admin_grant_role((select id from ids where name='cust2'), 'LISTENER', 'x y z') $$,
                 'P0001', 'FORBIDDEN', 'support: cannot approve listeners');
reset role;

select pg_temp.as_user((select id from ids where name='safe'), 'aal2');
select lives_ok($$ select public.admin_set_account_status((select id from ids where name='cust2'), 'SUSPENDED', 'safety test') $$,
                'safety: can suspend an account');
select throws_ok($$ select public.admin_set_account_status((select id from ids where name='super'), 'SUSPENDED', 'coup attempt') $$,
                 'P0001', 'FORBIDDEN', 'safety: cannot suspend a super admin');
reset role;

-- Service role (Edge Functions) can use the server-state helpers.
set local role service_role;
select is((public.rate_limit_hit('test', 'subject', 1, 60) ->> 'allowed')::boolean, true, 'service: rate limiter usable');
reset role;

select * from finish();
rollback;
