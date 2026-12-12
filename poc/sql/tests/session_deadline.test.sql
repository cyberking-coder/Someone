begin;
select plan(15);

create temp table t as select gen_random_uuid() as s1, gen_random_uuid() as s2;
insert into poc.sessions(id, state, allowed_seconds) select s1, 'READY', 180 from t;
insert into poc.sessions(id, state, allowed_seconds) select s2, 'READY', 600 from t;

-- connect: deadline = now + allowed
select is((select state::text from poc.on_connected((select s1 from t), 'evt-1', now())), 'ACTIVE', 'both connected => ACTIVE');
select ok((select abs(extract(epoch from deadline_at - now()) - 180) < 1 from poc.sessions where id=(select s1 from t)),
          'deadline_at = server now + 180s');

-- duplicate provider event is ignored
select lives_ok($$select poc.on_connected((select s1 from t), 'evt-1', now())$$, 'duplicate webhook does not error');
select is((select count(*)::int from poc.session_segments where session_id=(select s1 from t)), 1, 'duplicate webhook does not open second segment');

-- simulate 100 delivered seconds by backdating the open segment
update poc.sessions set segment_started_at = now() - interval '100 seconds' where id=(select s1 from t);
select is((select state::text from poc.on_disconnected((select s1 from t), 'evt-2', now())), 'RECONNECTING', 'drop => RECONNECTING');
select is((select delivered_seconds from poc.sessions where id=(select s1 from t)), 100, 'delivered time paused at 100s');
select ok((select deadline_at is null and abs(extract(epoch from grace_deadline_at - now()) - 60) < 1
             from poc.sessions where id=(select s1 from t)), 'grace deadline = 60s, time deadline cleared');

-- out-of-order: a stale disconnect for a RECONNECTING session is a no-op
select is((select delivered_seconds from poc.on_disconnected((select s1 from t), 'evt-2b', now())), 100, 'out-of-order disconnect ignored');

-- reconnect after 30s of grace: remaining = 80s
update poc.sessions set disconnected_at = now() - interval '30 seconds' where id=(select s1 from t);
select is((select state::text from poc.on_connected((select s1 from t), 'evt-3', now())), 'ACTIVE', 'reconnect => ACTIVE');
select ok((select abs(extract(epoch from deadline_at - now()) - 80) < 1 from poc.sessions where id=(select s1 from t)),
          'after reconnect deadline = remaining 80s');
select is((select grace_used_seconds from poc.sessions where id=(select s1 from t)), 30, 'grace usage accounted');

-- sweeper: nothing due yet; force deadline into the past
select is((select count(*)::int from poc.claim_due_sessions('w1')), 0, 'nothing claimed before deadline');
update poc.sessions set deadline_at = now() - interval '1 second', segment_started_at = now() - interval '500 seconds'
 where id=(select s1 from t);
select is((select reason from poc.claim_due_sessions('w1') where session_id=(select s1 from t)), 'ALLOWED_TIME_ELAPSED', 'due session claimed');
select is((select count(*)::int from poc.claim_due_sessions('w2')), 0, 'second sweeper cannot re-claim');

-- reconciliation caps delivered at allowed even though segment ran 500s
select is((select delivered_seconds from poc.complete_session((select s1 from t))), 180, 'delivered capped at allowed (no over-billing on late termination)');

select * from finish();
rollback;
