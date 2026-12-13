-- D-002 / D-016 session timer v2. now() is fixed inside the transaction, so elapsed time
-- is simulated by back-dating timestamps.
begin;
select plan(51);

create temp table t as select gen_random_uuid() s1, gen_random_uuid() s2, gen_random_uuid() s3, gen_random_uuid() s4, gen_random_uuid() s5;
insert into poc.sessions(id, state, allowed_seconds)
select x, 'READY', a from t, lateral (values (s1, 600), (s2, 180), (s3, 600), (s4, 600), (s5, 600)) v(x, a);
create function pg_temp.s(n int) returns uuid language sql as $$ select case n when 1 then s1 when 2 then s2 when 3 then s3 when 4 then s4 else s5 end from t $$;
create function pg_temp.row(n int) returns poc.sessions language sql as $$ select * from poc.sessions where id = pg_temp.s(n) $$;
create function pg_temp.secs(ts timestamptz) returns numeric language sql as $$ select round(extract(epoch from ts - now())) $$;
create function pg_temp.back(n int, col text, secs int) returns void language plpgsql as $$
begin execute format('update poc.sessions set %I = %I - make_interval(secs => %s) where id = %L', col, col, secs, pg_temp.s(n)); end $$;

-- ---- waiting room: no accrual until both present AND recording ready ---------------------
select is((poc.on_connected(pg_temp.s(1), 'e1', now())).state::text, 'CONNECTING', 'first participant -> CONNECTING');
select is((poc.on_connected(pg_temp.s(1), 'e2', now())).state::text, 'CONNECTING', 'both present, recording not ready -> still CONNECTING');
select ok((pg_temp.row(1)).deadline_at is null and (pg_temp.row(1)).segment_started_at is null, 'no deadline and no accrual before recording ready');
create temp table v0 as select (pg_temp.row(1)).state_version v;
select is((poc.on_recording_ready(pg_temp.s(1), 'e3', now())).state::text, 'ACTIVE', 'recording ready -> ACTIVE');
select is(pg_temp.secs((pg_temp.row(1)).deadline_at), 600::numeric, 'deadline = server now + allowed');
select ok((pg_temp.row(1)).state_version > (select v from v0), 'state_version incremented');

-- ---- duplicates / out of order ---------------------------------------------------------
select lives_ok($$select poc.on_connected(pg_temp.s(1), 'e2', now())$$, 'duplicate webhook does not error');
select is((pg_temp.row(1)).participants_present::int, 2, 'duplicate join not double-counted');
select is((select count(*)::int from poc.session_segments where session_id = pg_temp.s(1)), 1, 'one segment');

-- ---- disconnect / reconnect -------------------------------------------------------------
select pg_temp.back(1, 'segment_started_at', 100);
select is((poc.on_disconnected(pg_temp.s(1), 'e4', now())).state::text, 'RECONNECTING', 'drop -> RECONNECTING');
select is((pg_temp.row(1)).delivered_seconds, 100, 'delivered paused at 100 s');
select ok((pg_temp.row(1)).deadline_at is null and pg_temp.secs((pg_temp.row(1)).grace_deadline_at) = 60, 'grace 60 s, time deadline cleared');
select is((poc.on_disconnected(pg_temp.s(1), 'e4', now())).delivered_seconds, 100, 'replayed disconnect ignored');
select pg_temp.back(1, 'disconnected_at', 30);
select is((poc.on_connected(pg_temp.s(1), 'e5', now())).state::text, 'ACTIVE', 'reconnect -> ACTIVE');
select is(pg_temp.secs((pg_temp.row(1)).deadline_at), 500::numeric, 'deadline = remaining 500 s');
select is((pg_temp.row(1)).total_reconnect_seconds, 30, 'total_reconnect_seconds accounted');

-- ---- D-016 recording interruption --------------------------------------------------------
select pg_temp.back(1, 'segment_started_at', 20);
select is((poc.on_recording_interrupted(pg_temp.s(1), 'e6', now())).state::text, 'RECORDING_PAUSED', 'interruption -> RECORDING_PAUSED');
select is((pg_temp.row(1)).delivered_seconds, 120, 'timer paused: delivered frozen at 120 s');
select ok((pg_temp.row(1)).deadline_at is null, 'no allowed-time deadline while paused');
select is(pg_temp.secs((pg_temp.row(1)).recording_recovery_deadline_at), 15::numeric, 'one recovery window of 15 s');
select is((poc.on_recording_ready(pg_temp.s(1), 'e7', now())).state::text, 'ACTIVE', 'recovery -> ACTIVE');
select is(pg_temp.secs((pg_temp.row(1)).deadline_at), 480::numeric, 'deadline resumes with remaining 480 s');
select is((poc.on_recording_interrupted(pg_temp.s(1), 'e8', now())).state::text, 'ENDING', 'second interruption ends the session');
select is((pg_temp.row(1)).termination_reason, 'RECORDING_FAILED', 'reason RECORDING_FAILED');
select is((select count(*)::int from poc.termination_jobs where session_id = pg_temp.s(1)), 1, 'durable termination job created in same tx');
select is((pg_temp.row(1)).recording_coverage, 'PARTIAL', 'interrupted conversation is never marked fully recorded');
select is((select array_agg(resolution order by started_at) from poc.recording_coverage_gaps where session_id = pg_temp.s(1)),
          array['RECOVERED','SESSION_ENDED'], 'both coverage gaps recorded and closed');
select is((select count(*)::int from poc.incidents where session_id = pg_temp.s(1) and kind = 'RECORDING_INTERRUPTED'), 2, 'an incident per interruption');

-- ---- deadline -> job; accrual stops at request time; delivered <= allowed ---------------
select poc.on_connected(pg_temp.s(2), 'f1', now()); select poc.on_connected(pg_temp.s(2), 'f2', now());
select poc.on_recording_ready(pg_temp.s(2), 'f3', now());
select is((select count(*)::int from poc.claim_due_sessions('w1') where session_id = pg_temp.s(2)), 0, 'nothing claimed before deadline');
update poc.sessions set deadline_at = now() - interval '1 second', segment_started_at = now() - interval '500 seconds' where id = pg_temp.s(2);
select is((select reason from poc.claim_due_sessions('w1') where session_id = pg_temp.s(2)), 'ALLOWED_TIME_ELAPSED', 'due session claimed');
select is((pg_temp.row(2)).delivered_seconds, 180, 'delivered capped at allowed (late termination never over-bills)');
select ok((pg_temp.row(2)).termination_requested_at is not null and (pg_temp.row(2)).state = 'ENDING', 'ENDING with termination_requested_at');
select is((select count(*)::int from poc.claim_due_sessions('w2') where session_id = pg_temp.s(2)), 0, 'second sweeper cannot re-claim');
select is(poc.request_termination(pg_temp.s(2), 'ADMIN'), (select id from poc.termination_jobs where session_id = pg_temp.s(2)), 'request_termination is idempotent');

-- ---- termination job: lease, retry with backoff, confirm --------------------------------
create temp table j1 as select * from poc.claim_termination_jobs('enf-A') where session_id = pg_temp.s(2);
select is((select attempt from j1), 1, 'job claimed, attempt 1');
select is((select count(*)::int from poc.claim_termination_jobs('enf-B') where session_id = pg_temp.s(2)), 0, 'leased job not double-claimed');
select is(poc.fail_termination((select job_id from j1), (select lease_token from j1), 'provider 503'), 'RETRY_SCHEDULED', 'failure -> retry scheduled');
select is((select count(*)::int from poc.claim_termination_jobs('enf-B') where session_id = pg_temp.s(2)), 0, 'not retried before backoff');
update poc.termination_jobs set next_attempt_at = now() - interval '1 second' where session_id = pg_temp.s(2);
create temp table j2 as select * from poc.claim_termination_jobs('enf-B') where session_id = pg_temp.s(2);
select is(poc.confirm_termination((select job_id from j1), (select lease_token from j1)), 'STALE_LEASE', 'stale enforcer cannot confirm');
select is(poc.confirm_termination((select job_id from j2), (select lease_token from j2)), 'CONFIRMED', 'second attempt confirms');
select ok((pg_temp.row(2)).state = 'COMPLETED' and (pg_temp.row(2)).termination_confirmed_at is not null
          and (pg_temp.row(2)).termination_attempt_count = 2, 'session COMPLETED, confirmed_at set, 2 attempts recorded');

-- ---- escalation after repeated failures --------------------------------------------------
select poc.request_termination(pg_temp.s(3), 'ADMIN');
do $$ declare j record; i int; begin
  for i in 1..4 loop
    update poc.termination_jobs set next_attempt_at = now() - interval '1 second' where session_id = pg_temp.s(3);
    select * into j from poc.claim_termination_jobs('enf') where session_id = pg_temp.s(3);
    perform poc.fail_termination(j.job_id, j.lease_token, 'down');
  end loop; end $$;
update poc.termination_jobs set next_attempt_at = now() - interval '1 second' where session_id = pg_temp.s(3);
create temp table j3 as select * from poc.claim_termination_jobs('enf') where session_id = pg_temp.s(3);
select is(poc.fail_termination((select job_id from j3), (select lease_token from j3), 'down'), 'ESCALATED', 'escalated after 5 failed attempts (still retried, never abandoned)');
select is((select count(*)::int from poc.incidents where session_id = pg_temp.s(3) and kind = 'TERMINATION_ESCALATED'), 1, 'operational incident raised once');

-- ---- reconciliation: provider still lists a room for a finished session ---------------------
select is(poc.reconcile_terminations(array[pg_temp.s(2)]), 1, 'orphan room for COMPLETED session re-enqueued');
select is((select status from poc.termination_jobs where session_id = pg_temp.s(2)), 'PENDING', 'job reopened');

-- ---- grace and recording-recovery deadlines -----------------------------------------------
select poc.on_connected(pg_temp.s(4), 'g1', now()); select poc.on_connected(pg_temp.s(4), 'g2', now());
select poc.on_recording_ready(pg_temp.s(4), 'g3', now()); select poc.on_disconnected(pg_temp.s(4), 'g4', now());
update poc.sessions set grace_deadline_at = now() - interval '1 second' where id = pg_temp.s(4);
select poc.on_connected(pg_temp.s(5), 'h1', now()); select poc.on_connected(pg_temp.s(5), 'h2', now());
select poc.on_recording_ready(pg_temp.s(5), 'h3', now()); select poc.on_recording_interrupted(pg_temp.s(5), 'h4', now());
update poc.sessions set recording_recovery_deadline_at = now() - interval '1 second' where id = pg_temp.s(5);
create temp table due as select * from poc.claim_due_sessions('w3');
select is((select reason from due where session_id = pg_temp.s(4)), 'RECONNECTION_GRACE_EXPIRED', 'grace expiry ends the session');
select is((select reason from due where session_id = pg_temp.s(5)), 'RECORDING_FAILED', 'recording not recovered in 15 s ends the session');

-- expired sessions cannot be reopened; no countdown before consent
select is((poc.on_connected(pg_temp.s(2), 'z1', now())).state::text, 'COMPLETED', 'join after completion does not reopen the session');
select is((poc.on_recording_ready(pg_temp.s(2), 'z2', now())).state::text, 'COMPLETED', 'recording event after completion is ignored');
insert into poc.sessions(id, state, allowed_seconds) values ('00000000-0000-4000-8000-0000000000c0', 'CONSENT_PENDING', 600);
select poc.on_connected('00000000-0000-4000-8000-0000000000c0', 'c1', now());
select poc.on_connected('00000000-0000-4000-8000-0000000000c0', 'c2', now());
select poc.on_recording_ready('00000000-0000-4000-8000-0000000000c0', 'c3', now());
select ok((select deadline_at is null and segment_started_at is null and state = 'CONSENT_PENDING'
             from poc.sessions where id = '00000000-0000-4000-8000-0000000000c0'), 'no countdown or accrual before both consents');

select throws_ok(format($$update poc.sessions set delivered_seconds = allowed_seconds + 1 where id = '%s'$$, pg_temp.s(3)),
  '23514', null, 'delivered_seconds can never exceed allowed_seconds');

select * from finish();
rollback;
