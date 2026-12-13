begin;
select plan(16);
create temp table u as select gen_random_uuid() c, gen_random_uuid() l, gen_random_uuid() x, gen_random_uuid() s, gen_random_uuid() s2;
insert into poc.accounts(user_id) select c from u union all select l from u union all select x from u;
insert into poc.sessions(id, state, allowed_seconds) select s, 'CONSENT_PENDING', 600 from u;
insert into poc.session_participants(session_id, user_id, role, rtc_identity)
select s, c, 'customer', 'c_' || gen_random_uuid() from u union all select s, l, 'listener', 'l_' || gen_random_uuid() from u;

select is((poc.authorize_rtc_token((select s from u), (select x from u), 'v1')).decision, 'NOT_A_PARTICIPANT', 'non-member refused');
select is((poc.authorize_rtc_token((select s from u), gen_random_uuid(), 'v1')).decision, 'UNAUTHENTICATED', 'unknown account refused');
select is((poc.authorize_rtc_token((select s from u), (select c from u), 'v1')).decision, 'CONSENT_REQUIRED', 'no token before consent');
select is(poc.give_consent((select s from u), (select c from u), 'v1'), 'WAITING_FOR_OTHER', 'customer consents');
select is((poc.authorize_rtc_token((select s from u), (select c from u), 'v1')).decision, 'CONSENT_REQUIRED', 'one consent is not enough');
select is(poc.give_consent((select s from u), (select l from u), 'v1'), 'READY', 'both consents -> READY');
select is((poc.authorize_rtc_token((select s from u), (select c from u), 'v1')).decision, 'ISSUE', 'token issued');
select ok((poc.authorize_rtc_token((select s from u), (select c from u), 'v1')).rtc_identity like 'c\_%', 'opaque server identity returned');
select is((poc.authorize_rtc_token((select s from u), (select c from u), 'v2')).decision, 'CONSENT_INVALID', 'consent to an old policy version is not valid');
update poc.accounts set suspended = true where user_id = (select l from u);
select is((poc.authorize_rtc_token((select s from u), (select l from u), 'v1')).decision, 'ACCOUNT_SUSPENDED', 'suspended account refused');
update poc.accounts set suspended = false where user_id = (select l from u);

-- one live session per participant
insert into poc.sessions(id, state, allowed_seconds) select s2, 'CONSENT_PENDING', 600 from u;
select throws_ok(format($$insert into poc.session_participants values ('%s','%s','customer','c2_x',null,null,null)$$, (select s2 from u), (select c from u)),
  'P0001', null, 'participant cannot join a second live session');

-- withdrawal ends the call; afterwards no token (refresh) is possible
select poc.on_connected((select s from u), 'w1', now()); select poc.on_connected((select s from u), 'w2', now());
select poc.on_recording_ready((select s from u), 'w3', now());
select ok(poc.withdraw_consent((select s from u), (select l from u)) is not null, 'withdrawal creates a termination job');
select is((select termination_reason from poc.sessions where id = (select s from u)), 'CONSENT_WITHDRAWN', 'reason recorded');
select is((poc.authorize_rtc_token((select s from u), (select c from u), 'v1')).decision, 'SESSION_TERMINATED', 'no token for a terminated session');

-- decline before start cancels without charge
insert into poc.accounts(user_id) values ('00000000-0000-4000-8000-0000000000d1'), ('00000000-0000-4000-8000-0000000000d2');
insert into poc.sessions(id, state, allowed_seconds) values ('00000000-0000-4000-8000-0000000000d0', 'CONSENT_PENDING', 180);
insert into poc.session_participants values ('00000000-0000-4000-8000-0000000000d0','00000000-0000-4000-8000-0000000000d1','customer','c_d',null,null,null);
select is(poc.decline_consent('00000000-0000-4000-8000-0000000000d0', '00000000-0000-4000-8000-0000000000d1'), 'CANCELLED_NO_CHARGE', 'decline cancels without charge');
select is((poc.authorize_rtc_token('00000000-0000-4000-8000-0000000000d0', '00000000-0000-4000-8000-0000000000d1', 'v1')).decision, 'SESSION_TERMINATED', 'no token after decline');
select * from finish();
rollback;
