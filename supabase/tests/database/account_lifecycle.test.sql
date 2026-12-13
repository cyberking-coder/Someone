-- Suspension, session revocation, deletion requests, role grant/revoke rules, audit, analytics,
-- idempotency and rate limiting (PRD §7, §8.4, §20.2).
begin;
\ir ../helpers/setup.psql
select plan(43);

create temp table ids (name text primary key, id uuid) on commit drop;
grant select on ids to anon, authenticated, service_role;
insert into ids values
  ('cust',  pg_temp.mkuser('lc-cust@example.test')),
  ('super', pg_temp.mkuser('lc-super@example.test')),
  ('super2',pg_temp.mkuser('lc-super2@example.test')),
  ('ops',   pg_temp.mkuser('lc-ops@example.test'));
select pg_temp.grant_role((select id from ids where name='super'), 'SUPER_ADMIN');
select pg_temp.grant_role((select id from ids where name='ops'), 'OPERATIONS');

-- A live auth session and refresh token for the customer.
insert into auth.sessions (id, user_id, created_at, updated_at, aal)
values ('11111111-1111-1111-1111-111111111111', (select id from ids where name='cust'), now(), now(), 'aal1');
insert into auth.refresh_tokens (token, user_id, revoked, created_at, updated_at, session_id)
values ('test-refresh-token', (select id::text from ids where name='cust'), false, now(), now(),
        '11111111-1111-1111-1111-111111111111');

-- get_my_account: routing data, no DOB.
select pg_temp.as_user((select id from ids where name='cust'));
select is(public.get_my_account() ->> 'status', 'ACTIVE', 'account summary: ACTIVE');
select is(public.get_my_account() -> 'roles', '["CUSTOMER"]'::jsonb, 'account summary: roles');
select is((public.get_my_account() ->> 'email_verified')::boolean, true, 'account summary: verified flag');
select ok(not (public.get_my_account() ? 'date_of_birth'), 'account summary: no date of birth');
select is((public.get_my_account() ->> 'mfa_verified')::boolean, false, 'account summary: aal1 reported');
reset role;

-- Suspension by operations (MFA) revokes sessions and blocks writes.
select pg_temp.as_user((select id from ids where name='ops'), 'aal2');
select throws_ok($$ select public.admin_set_account_status((select id from ids where name='cust'), 'SUSPENDED', '') $$,
                 'P0001', 'REASON_REQUIRED', 'suspension needs a reason');
select throws_ok($$ select public.admin_set_account_status((select id from ids where name='ops'), 'SUSPENDED', 'self') $$,
                 'P0001', 'SELF_ACTION_FORBIDDEN', 'cannot suspend self');
select throws_ok($$ select public.admin_set_account_status((select id from ids where name='cust'), 'DELETED', 'nope') $$,
                 'P0001', 'INVALID_STATUS', 'cannot set DELETED directly');
select lives_ok($$ select public.admin_set_account_status((select id from ids where name='cust'), 'SUSPENDED', 'policy breach test') $$,
                'operations suspends a customer');
reset role;
select is((select count(*)::int from auth.sessions where user_id = (select id from ids where name='cust')), 0,
          'suspension deleted auth sessions');
select is((select count(*)::int from auth.refresh_tokens where user_id = (select id::text from ids where name='cust')), 0,
          'suspension removed refresh tokens');
select is((select details from public.audit_logs where action = 'account.status_changed'
            and resource_id = (select id::text from ids where name='cust')),
          '{"to": "SUSPENDED", "from": "ACTIVE"}'::jsonb, 'suspension audited with from/to');

-- The suspended user's still-valid access token can no longer change anything.
select pg_temp.as_user((select id from ids where name='cust'));
select is(public.get_my_account() ->> 'status', 'SUSPENDED', 'suspended user sees SUSPENDED status');
update public.profiles set display_name = 'Should not change';
select is((select display_name from public.profiles), 'Test lc-cust', 'suspended user cannot edit profile');
select lives_ok($$ select public.request_account_deletion() $$, 'suspended user may still request deletion');
reset role;

-- Reinstate.
select pg_temp.as_user((select id from ids where name='ops'), 'aal2');
select lives_ok($$ select public.admin_set_account_status((select id from ids where name='cust'), 'ACTIVE', 'appeal upheld') $$,
                'operations reinstates the account');
reset role;

-- Deletion requests: idempotent, cancellable, single open request.
select pg_temp.as_user((select id from ids where name='cust'));
select is(public.request_account_deletion() ->> 'id', public.request_account_deletion() ->> 'id',
          'repeated deletion requests return the same open request');
select is((select count(*)::int from public.account_deletion_requests), 1, 'only one open request');
select is(public.cancel_account_deletion() ->> 'status', 'CANCELLED', 'request can be cancelled');
select throws_ok($$ select public.cancel_account_deletion() $$, 'P0001', 'NO_CANCELLABLE_REQUEST',
                 'nothing left to cancel');
select is(public.request_account_deletion() ->> 'status', 'REQUESTED', 'a new request can follow a cancellation');
select is((public.get_my_account() ->> 'deletion_requested')::boolean, true, 'account summary shows pending deletion');
reset role;

-- Role grants: super admin grants an admin role; revocation keeps history; last super admin kept.
select pg_temp.as_user((select id from ids where name='super'), 'aal2');
select lives_ok($$ select public.admin_grant_role((select id from ids where name='super2'), 'SUPPORT', 'new support agent') $$,
                'super admin grants SUPPORT');
select throws_ok($$ select public.admin_grant_role((select id from ids where name='super2'), 'SUPPORT', 'again') $$,
                 'P0001', 'ROLE_ALREADY_ACTIVE', 'duplicate active role refused');
select throws_ok($$ select public.admin_grant_role((select id from ids where name='super2'), 'SAFETY', '') $$,
                 'P0001', 'REASON_REQUIRED', 'grant needs a reason');
select lives_ok($$ select public.admin_revoke_role((select id from ids where name='super2'), 'SUPPORT', 'left the team') $$,
                'super admin revokes SUPPORT');
select throws_ok($$ select public.admin_revoke_role((select id from ids where name='super2'), 'SUPPORT', 'again') $$,
                 'P0001', 'ROLE_NOT_ACTIVE', 'revoking twice refused');
select throws_ok($$ select public.admin_revoke_role((select id from ids where name='super'), 'SUPER_ADMIN', 'step down') $$,
                 'P0001', 'LAST_SUPER_ADMIN', 'the last super admin cannot be removed');
select lives_ok($$ select public.admin_set_feature_flag('free_trials', true, 'enable for test') $$, 'super admin flips a flag');
reset role;
select is((select count(*)::int from public.role_assignments
            where user_id = (select id from ids where name='super2') and role = 'SUPPORT'), 1,
          'revoked assignment is kept as history');
select throws_ok($$ delete from public.role_assignments where role = 'SUPPORT' $$, 'P0001',
                 'APPEND_ONLY: revoke role assignments instead of deleting them', 'role history cannot be deleted');
select throws_ok($$ update public.role_assignments set revoked_at = null where role = 'SUPPORT' $$, 'P0001',
                 'APPEND_ONLY: role assignments can only be revoked once', 'a revocation cannot be undone');
select throws_ok($$ delete from public.audit_logs $$, 'P0001', 'APPEND_ONLY: audit_logs is append-only',
                 'audit log is append-only even for the owner');
select is((select count(*)::int from public.audit_logs where action in ('role.granted','role.revoked','feature_flag.changed')
            and actor_id = (select id from ids where name='super')), 3, 'grant, revoke and flag change audited');

-- Analytics: allow-listed events and properties only, pseudonymous ID.
select pg_temp.as_user((select id from ids where name='cust'));
select lives_ok($$ select public.track_event('app_opened', '{"platform":"android","email":"x@example.test"}') $$,
                'allow-listed event accepted');
select throws_ok($$ select public.track_event('conversation_topic', '{}') $$, 'P0001', 'UNKNOWN_EVENT',
                 'unknown events refused');
reset role;
select is((select allowed_properties from public.analytics_events order by created_at desc limit 1),
          '{"platform": "android"}'::jsonb, 'non-allow-listed property dropped');
select ok((select pseudonymous_user_id from public.analytics_events order by created_at desc limit 1)
          <> (select id::text from ids where name='cust'), 'user id is pseudonymised');

-- Idempotency and rate limit (service role).
set local role service_role;
select is(public.idempotency_begin('test', 'u1', 'key-0000000000000001', repeat('1', 64)) ->> 'state', 'NEW',
          'idempotency: first call is NEW');
select is(public.idempotency_begin('test', 'u1', 'key-0000000000000001', repeat('1', 64)) ->> 'state', 'IN_PROGRESS',
          'idempotency: concurrent duplicate is IN_PROGRESS');
select public.idempotency_complete('test', 'u1', 'key-0000000000000001', '{"ok":true}', 200);
select is(public.idempotency_begin('test', 'u1', 'key-0000000000000001', repeat('1', 64)) ->> 'state', 'REPLAY',
          'idempotency: completed key replays the stored response');
select is(public.idempotency_begin('test', 'u1', 'key-0000000000000001', repeat('2', 64)) ->> 'state', 'MISMATCH',
          'idempotency: same key with a different body is refused');
select is((select count(*)::int from (select public.rate_limit_hit('t2', 'ip-1', 3, 60) r from generate_series(1, 5)) x
            where (r ->> 'allowed')::boolean), 3, 'rate limit: only 3 of 5 allowed');
reset role;

select * from finish();
rollback;
