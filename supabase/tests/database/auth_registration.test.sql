-- Registration rules enforced by the database (PRD §8.3, §27 Authentication).
begin;
\ir ../helpers/setup.psql
select plan(22);

-- Valid registration creates profile, CUSTOMER role and policy acceptances.
select lives_ok($$ select pg_temp.mkuser('valid@example.test') $$, 'valid adult registration succeeds');
select is((select count(*)::int from public.profiles p join auth.users u on u.id = p.id
            where u.email = 'valid@example.test'), 1, 'profile created');
select is((select array_agg(ra.role::text) from public.role_assignments ra join auth.users u on u.id = ra.user_id
            where u.email = 'valid@example.test'), array['CUSTOMER'], 'only CUSTOMER role on signup');
select is((select count(*)::int from public.policy_acceptances pa join auth.users u on u.id = pa.user_id
            where u.email = 'valid@example.test'), 2, 'terms and privacy acceptance recorded');
select is((select count(*)::int from public.audit_logs a join auth.users u on a.resource_id = u.id::text
            where u.email = 'valid@example.test' and a.action = 'account.registered'), 1, 'registration audited');

-- Age: 18 completed years on today's date in Asia/Kolkata.
select lives_ok(format($$ select pg_temp.mkuser('eighteen@example.test', %L) $$,
                ((now() at time zone 'Asia/Kolkata')::date - interval '18 years')::date),
                'exactly 18 today (IST) is accepted');
select throws_ok(format($$ select pg_temp.mkuser('underage@example.test', %L) $$,
                 ((now() at time zone 'Asia/Kolkata')::date - interval '18 years' + interval '1 day')::date),
                 'P0001', 'UNDERAGE', 'one day short of 18 is rejected');
select is((select count(*)::int from auth.users where email = 'underage@example.test'), 0,
          'no auth user left behind for an underage signup');
select throws_ok($$ select pg_temp.mkuser('future@example.test', (now() + interval '2 days')::date) $$,
                 'P0001', 'INVALID_DATE_OF_BIRTH', 'future date of birth rejected');
select throws_ok($$ select pg_temp.mkuser('ancient@example.test', date '1899-12-31') $$,
                 'P0001', 'INVALID_DATE_OF_BIRTH', 'implausible date of birth rejected');
select throws_ok($$ select pg_temp.mkuser('baddob@example.test', p_meta => jsonb_build_object(
                     'display_name','X','date_of_birth','not-a-date','preferred_language','en',
                     'accepted_policy_version_ids', to_jsonb(private.required_policy_ids()))) $$,
                 'P0001', 'INVALID_DATE_OF_BIRTH', 'malformed date of birth rejected');

-- Policies must be accepted explicitly.
select throws_ok($$ select pg_temp.mkuser('nopolicy@example.test', p_meta => jsonb_build_object(
                     'display_name','X','date_of_birth','1990-01-01','preferred_language','en')) $$,
                 'P0001', 'POLICY_ACCEPTANCE_REQUIRED', 'missing policy acceptance rejected');
select throws_ok($$ select pg_temp.mkuser('onepolicy@example.test', p_meta => jsonb_build_object(
                     'display_name','X','date_of_birth','1990-01-01','preferred_language','en',
                     'accepted_policy_version_ids', jsonb_build_array((private.required_policy_ids())[1]))) $$,
                 'P0001', 'POLICY_ACCEPTANCE_REQUIRED', 'accepting only one policy rejected');
select throws_ok($$ select pg_temp.mkuser('oldpolicy@example.test', p_meta => jsonb_build_object(
                     'display_name','X','date_of_birth','1990-01-01','preferred_language','en',
                     'accepted_policy_version_ids', jsonb_build_array(gen_random_uuid(), gen_random_uuid()))) $$,
                 'P0001', 'POLICY_ACCEPTANCE_REQUIRED', 'unknown policy ids rejected');

-- Field validation.
select throws_ok($$ select pg_temp.mkuser('xss@example.test', p_meta => jsonb_build_object(
                     'display_name','<script>','date_of_birth','1990-01-01','preferred_language','en',
                     'accepted_policy_version_ids', to_jsonb(private.required_policy_ids()))) $$,
                 'P0001', 'INVALID_REGISTRATION', 'markup in display name rejected');
select throws_ok($$ select pg_temp.mkuser('lang@example.test', p_meta => jsonb_build_object(
                     'display_name','X','date_of_birth','1990-01-01','preferred_language','fr',
                     'accepted_policy_version_ids', to_jsonb(private.required_policy_ids()))) $$,
                 'P0001', 'INVALID_REGISTRATION', 'unsupported language rejected');
select throws_ok($$ select pg_temp.mkuser('noname@example.test', p_meta => jsonb_build_object(
                     'display_name','   ','date_of_birth','1990-01-01','preferred_language','en',
                     'accepted_policy_version_ids', to_jsonb(private.required_policy_ids()))) $$,
                 'P0001', 'INVALID_REGISTRATION', 'blank display name rejected');

-- Role escalation through signup metadata is ignored.
select lives_ok($$ select pg_temp.mkuser('sneaky@example.test', p_meta => jsonb_build_object(
                     'display_name','Sneaky','date_of_birth','1990-01-01','preferred_language','en',
                     'role','SUPER_ADMIN','roles', jsonb_build_array('SUPER_ADMIN'),
                     'accepted_policy_version_ids', to_jsonb(private.required_policy_ids()))) $$,
                'signup with role metadata still succeeds');
select is((select array_agg(ra.role::text) from public.role_assignments ra join auth.users u on u.id = ra.user_id
            where u.email = 'sneaky@example.test'), array['CUSTOMER'], 'metadata roles are ignored');

-- Emergency switches.
update public.feature_flags set enabled = false where key = 'registration';
select throws_ok($$ select pg_temp.mkuser('closed@example.test') $$, 'P0001', 'REGISTRATION_CLOSED',
                 'registration switch off blocks signup');
update public.feature_flags set enabled = true where key = 'registration';
update public.feature_flags set enabled = true where key = 'maintenance_mode';
select throws_ok($$ select pg_temp.mkuser('maint@example.test') $$, 'P0001', 'REGISTRATION_CLOSED',
                 'maintenance mode blocks signup');
update public.feature_flags set enabled = false where key = 'maintenance_mode';

-- Policy versions are immutable once published.
select throws_ok($$ update public.policy_versions set content_hash = repeat('c', 64) where version = 'test-1' $$,
                 'P0001', 'APPEND_ONLY: policy_versions is append-only', 'published policy text cannot change');

select * from finish();
rollback;
