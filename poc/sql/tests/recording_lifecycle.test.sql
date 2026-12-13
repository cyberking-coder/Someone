-- D-005 recording lifecycle v2: claim -> confirm(commit) -> delete -> verify -> complete,
-- fencing tokens, lease expiry, atomic report+hold, audit of every attempt.
-- Lease expiry is simulated by moving lease_expires_at into the past (now() is fixed in a tx).
begin;
select plan(65);

create temp table rec(name text primary key, id uuid, session uuid);
create function pg_temp.mk(p_name text, p_status text, p_exp interval) returns uuid language plpgsql as $$
declare s uuid := gen_random_uuid(); r uuid := gen_random_uuid();
begin
  insert into poc.call_recordings(id, session_id, bucket, object_key, status, sha256_hex, expires_at)
  values (r, s, 'someone-call-recordings-dev', format('recordings/2026/12/13/%s/%s.ogg', s, r),
          p_status::poc.recording_status, repeat('a', 64), now() + p_exp);
  insert into rec values (p_name, r, s);
  return r;
end $$;
create function pg_temp.id(p text) returns uuid language sql as $$ select id from rec where name = p $$;
create function pg_temp.sess(p text) returns uuid language sql as $$ select session from rec where name = p $$;
create function pg_temp.st(p text) returns text language sql as $$
  select status::text from poc.call_recordings where id = (select id from rec where name = p) $$;
create function pg_temp.fence(p text) returns bigint language sql as $$
  select fence from poc.call_recordings where id = (select id from rec where name = p) $$;
create function pg_temp.expire(p text) returns void language sql as $$
  update poc.call_recordings set lease_expires_at = now() - interval '1 second' where id = (select id from rec where name = p) $$;
create function pg_temp.report(p text, k text) returns jsonb language sql as $$
  select poc.create_safety_report(pg_temp.sess(p), '00000000-0000-4000-8000-000000000001', 'harassment', k) $$;

-- Isolate from rows left by other suites: only our recordings are expired.
update poc.call_recordings set expires_at = now() + interval '10 years' where status in ('UPLOADED','VERIFIED');

select pg_temp.mk('fresh',   'VERIFIED', interval '23 hours');
select pg_temp.mk('happy',   'VERIFIED', interval '-1 minute');
select pg_temp.mk('before',  'VERIFIED', interval '-1 minute');
select pg_temp.mk('during',  'VERIFIED', interval '-1 minute');
select pg_temp.mk('aftc_ok', 'VERIFIED', interval '-1 minute');
select pg_temp.mk('aftc_gone','VERIFIED', interval '-1 minute');
select pg_temp.mk('crash1',  'VERIFIED', interval '-1 minute');
select pg_temp.mk('crash2',  'VERIFIED', interval '-1 minute');
select pg_temp.mk('crash3',  'VERIFIED', interval '-1 minute');
select pg_temp.mk('expired', 'VERIFIED', interval '-1 minute');
select pg_temp.mk('retry',   'VERIFIED', interval '-1 minute');
select pg_temp.mk('upload',  'RECORDING', interval '1 day');
select pg_temp.mk('at_exp',  'VERIFIED', interval '0 seconds');   -- expires exactly now

-- 1. PII-free object keys -----------------------------------------------------------------
select throws_ok(
  $$insert into poc.call_recordings(session_id, bucket, object_key)
    values (gen_random_uuid(), 'b', 'recordings/2026/12/12/priya-sharma@example.com/x.ogg')$$,
  '23514', null, 'object keys containing names/emails are rejected');

-- 2. Report BEFORE claim (atomic report + hold) -------------------------------------------
select is(pg_temp.report('before', 'k-before')->'holds'->0->>'outcome', 'PRESERVATION_PENDING', 'report before claim: hold created in same call');
select is((select count(*)::int from poc.safety_reports r join poc.evidence_holds h on h.report_id = r.id
            where r.idempotency_key = 'k-before'), 1, 'report row and hold row exist together');

-- 2b. Report exactly AT expiry (expires_at = now()), before the cleanup run --------------
select is(pg_temp.report('at_exp', 'k-at-exp')->'holds'->0->>'outcome', 'PRESERVATION_PENDING', 'report at the expiry instant still wins');

-- 3. Claim ---------------------------------------------------------------------------------
create temp table c1 as select * from poc.claim_cleanup_jobs('worker-A', 100, 120);
select ok(not exists(select 1 from c1 where recording_id = pg_temp.id('fresh')), 'unexpired recording not claimed');
select ok(not exists(select 1 from c1 where recording_id = pg_temp.id('before')), 'held recording not claimed');
select is((select count(*)::int from c1), 9, 'all expired, unheld recordings claimed');
select ok((select bool_and(phase = 'DELETE') from c1), 'fresh claims have phase DELETE');
select is((select count(distinct fence)::int from c1), 9, 'every claim has a unique fencing token');
select is((select count(*)::int from poc.claim_cleanup_jobs('worker-B', 100, 120)), 0, 'concurrent second claim gets nothing (lease not expired)');

-- 4. Happy path ----------------------------------------------------------------------------
select is(poc.confirm_deletion(pg_temp.id('happy'), pg_temp.fence('happy'), 'worker-A'), 'COMMITTED', 'confirm commits');
select is(pg_temp.st('happy'), 'DELETION_COMMITTED', 'state DELETION_COMMITTED');
select is(poc.complete_cleanup_job(pg_temp.id('happy'), pg_temp.fence('happy'), false, null, 'worker-A'), 'DELETED', 'verified absent -> DELETED');
select is((select array_agg(action order by id) from poc.audit_logs where resource_id = pg_temp.id('happy')),
          array['cleanup.claimed','cleanup.committed','recording.deleted'], 'audit trail claim/commit/delete');

-- 5. Report DURING claim (claimed, not committed) ------------------------------------------
create temp table f_during as select pg_temp.fence('during') f;
select is(pg_temp.report('during', 'k-during')->'holds'->0->>'outcome', 'PRESERVATION_PENDING', 'report during claim wins');
select is(poc.confirm_deletion(pg_temp.id('during'), (select f from f_during), 'worker-A'), 'STALE_FENCE', 'old fence cannot confirm after hold');
select is(poc.complete_cleanup_job(pg_temp.id('during'), (select f from f_during), false, null, 'worker-A'), 'STALE_FENCE', 'old fence cannot complete');
select is(pg_temp.st('during'), 'PRESERVATION_PENDING', 'still preserved');

-- 6. Report AFTER commit, delete fails (object survives) -> preservation wins -----------------
select is(poc.confirm_deletion(pg_temp.id('aftc_ok'), pg_temp.fence('aftc_ok'), 'worker-A'), 'COMMITTED', 'commit');
select is(pg_temp.report('aftc_ok', 'k-aftc-ok')->'holds'->0->>'outcome', 'EVIDENCE_MAY_BE_UNAVAILABLE', 'report after commit is told honestly');
select is(poc.complete_cleanup_job(pg_temp.id('aftc_ok'), pg_temp.fence('aftc_ok'), true, 'r2 503', 'worker-A'), 'PRESERVATION_PENDING', 'object survived -> preserved instead of deleted');
select is((select outcome from poc.evidence_holds where recording_id = pg_temp.id('aftc_ok')), 'PRESERVATION_PENDING', 'hold outcome updated');

-- 7. Report AFTER commit, object gone -------------------------------------------------------
select is(poc.confirm_deletion(pg_temp.id('aftc_gone'), pg_temp.fence('aftc_gone'), 'worker-A'), 'COMMITTED', 'commit');
select pg_temp.report('aftc_gone', 'k-aftc-gone');
select is(poc.complete_cleanup_job(pg_temp.id('aftc_gone'), pg_temp.fence('aftc_gone'), false, null, 'worker-A'), 'DELETED_EVIDENCE_UNAVAILABLE', 'deleted before hold applied is recorded truthfully');
select is((select outcome from poc.evidence_holds where recording_id = pg_temp.id('aftc_gone')), 'EVIDENCE_UNAVAILABLE', 'hold outcome EVIDENCE_UNAVAILABLE');

-- 8. Worker crash after claim; lease expires; reclaim with new fence ------------------------
create temp table f_c1 as select pg_temp.fence('crash1') f;
select pg_temp.expire('crash1');
create temp table c2 as select * from poc.claim_cleanup_jobs('worker-B', 100, 120);
select is((select phase from c2 where recording_id = pg_temp.id('crash1')), 'DELETE', 'expired claim reclaimed');
select ok((select fence from c2 where recording_id = pg_temp.id('crash1')) > (select f from f_c1), 'new fence is greater');
select is(poc.confirm_deletion(pg_temp.id('crash1'), (select f from f_c1), 'worker-A'), 'STALE_FENCE', 'stale worker A cannot confirm');
select is(poc.confirm_deletion(pg_temp.id('crash1'), pg_temp.fence('crash1'), 'worker-B'), 'COMMITTED', 'worker B confirms');

-- 9. Worker crash after commit -> RESUME; stale worker cannot complete ------------------------
select is(poc.confirm_deletion(pg_temp.id('crash2'), pg_temp.fence('crash2'), 'worker-A'), 'COMMITTED', 'commit');
create temp table f_c2 as select pg_temp.fence('crash2') f;
select pg_temp.expire('crash2');
select is((select phase from poc.claim_cleanup_jobs('worker-C', 100, 120) where recording_id = pg_temp.id('crash2')), 'RESUME', 'committed + expired -> RESUME');
select is(pg_temp.st('crash2'), 'DELETION_COMMITTED', 'never reverts from commit');
select is(poc.complete_cleanup_job(pg_temp.id('crash2'), (select f from f_c2), false, null, 'worker-A'), 'STALE_FENCE', 'stale worker A cannot complete');
select is(poc.complete_cleanup_job(pg_temp.id('crash2'), pg_temp.fence('crash2'), false, null, 'worker-C'), 'DELETED', 'worker C completes');

-- 10. Crash after commit with a later hold -> VERIFY_ONLY -----------------------------------
select is(poc.confirm_deletion(pg_temp.id('crash3'), pg_temp.fence('crash3'), 'worker-A'), 'COMMITTED', 'commit');
select pg_temp.report('crash3', 'k-crash3');
select pg_temp.expire('crash3');
select is((select phase from poc.claim_cleanup_jobs('worker-D', 100, 120) where recording_id = pg_temp.id('crash3')), 'VERIFY_ONLY', 'held + committed -> VERIFY_ONLY (no delete)');
select is(poc.complete_cleanup_job(pg_temp.id('crash3'), pg_temp.fence('crash3'), true, null, 'worker-D'), 'PRESERVATION_PENDING', 'object present -> preserved');

-- 11. Confirm after lease expiry (not yet reclaimed) ---------------------------------------
select pg_temp.expire('expired');
select is(poc.confirm_deletion(pg_temp.id('expired'), pg_temp.fence('expired'), 'worker-A'), 'LEASE_EXPIRED', 'expired lease cannot confirm');

-- 12. Delete failure without hold -> RETRY, stays committed ---------------------------------
select is(poc.confirm_deletion(pg_temp.id('retry'), pg_temp.fence('retry'), 'worker-A'), 'COMMITTED', 'commit');
select is(poc.complete_cleanup_job(pg_temp.id('retry'), pg_temp.fence('retry'), true, 'r2 timeout', 'worker-A'), 'RETRY', 'delete failure -> RETRY');
select is((select phase from poc.claim_cleanup_jobs('worker-E', 100, 120) where recording_id = pg_temp.id('retry')), 'RESUME', 'retried as RESUME');

-- 13. Database-level invariants --------------------------------------------------------------
select throws_ok(format($$update poc.call_recordings set status='DELETION_COMMITTED', fence=1 where id='%s'$$, pg_temp.id('before')),
  'P0001', null, 'trigger: cannot commit under an active hold');
select throws_ok(format($$update poc.call_recordings set status='DELETED' where id='%s'$$, pg_temp.id('fresh')),
  'P0001', null, 'trigger: DELETED only from DELETION_COMMITTED');
select throws_ok(format($$update poc.call_recordings set status='VERIFIED' where id='%s'$$, pg_temp.id('happy')),
  'P0001', null, 'trigger: DELETED is terminal');

-- 14. Report idempotency ---------------------------------------------------------------------
select ok((pg_temp.report('before', 'k-before')->>'replayed')::boolean, 'replayed report returns original');
select is((select count(*)::int from poc.evidence_holds where recording_id = pg_temp.id('before')), 1, 'replay created no duplicate hold');
select throws_ok(format($$select poc.create_safety_report('%s', gen_random_uuid(), 'x', 'k-before')$$, pg_temp.sess('during')),
  'P0001', null, 'idempotency key reused for a different report is refused');

-- 15. Hold before upload completes ----------------------------------------------------------
select is(pg_temp.report('upload', 'k-upload')->'holds'->0->>'outcome', 'HOLD_PENDING_UPLOAD', 'hold mid-call');
select is(poc.mark_uploaded(pg_temp.id('upload'), 1000, repeat('a', 64), now() + interval '24 hours'), 'PRESERVATION_PENDING', 'upload of held recording goes straight to preservation');

-- 16. Preservation hash check + report on a deleted recording + rejected attempts audited --
select is(poc.mark_preserved(pg_temp.id('before'), 'someone-safety-evidence-dev',
          format('evidence/%s/%s.ogg', gen_random_uuid(), gen_random_uuid()), repeat('b', 64)), 'HASH_MISMATCH', 'hash mismatch refused');
select is(pg_temp.report('happy', 'k-deleted')->'holds'->0->>'outcome', 'EVIDENCE_UNAVAILABLE', 'report after deletion: EVIDENCE_UNAVAILABLE');
select ok((select count(*) from poc.audit_logs where action in ('cleanup.confirm_rejected','cleanup.complete_rejected')) >= 5,
          'every rejected attempt is audited');

-- 17. Evidence copy failure: preservation stays pending and cleanup never touches it ---------
select is(poc.mark_preserved(pg_temp.id('during'), 'someone-safety-evidence-dev',
          format('evidence/%s/%s.ogg', gen_random_uuid(), gen_random_uuid()), repeat('c', 64)), 'HASH_MISMATCH', 'failed/corrupt evidence copy is not marked preserved');
update poc.call_recordings set expires_at = now() - interval '1 day' where id = pg_temp.id('during');
select ok(not exists(select 1 from poc.claim_cleanup_jobs('worker-F', 100, 120) where recording_id = pg_temp.id('during')),
          'PRESERVATION_PENDING is never claimed for deletion, even long after expiry');
select is(poc.mark_preserved(pg_temp.id('during'), 'someone-safety-evidence-dev',
          format('evidence/%s/%s.ogg', gen_random_uuid(), gen_random_uuid()), repeat('a', 64)), 'PRESERVED', 'retry of the copy succeeds');

-- 18. D-016: a safety complaint is accepted even with no recording evidence ---------------
select is(poc.create_safety_report(gen_random_uuid(), '00000000-0000-4000-8000-000000000001', 'harassment', 'k-no-evidence')->'holds',
          '[]'::jsonb, 'report accepted when no recording exists');

-- 19. D-017 chain of custody and access control ----------------------------------------------
select ok((select evidence_sha256_hex = sha256_hex and preserved_at is not null and evidence_size_bytes is not distinct from size_bytes
             from poc.call_recordings where id = pg_temp.id('during')), 'preserved copy carries verified hash, size and time');
create temp table hc as select case_id from poc.evidence_holds where recording_id = pg_temp.id('during') limit 1;
select is(poc.authorize_evidence_playback(pg_temp.id('during'), gen_random_uuid(), 'support_agent', (select case_id from hc), true), 'ROLE_NOT_PERMITTED', 'support agents cannot listen');
select is(poc.authorize_evidence_playback(pg_temp.id('during'), gen_random_uuid(), 'safety_investigator', (select case_id from hc), false), 'MFA_REQUIRED', 'MFA required');
select is(poc.authorize_evidence_playback(pg_temp.id('during'), gen_random_uuid(), 'safety_investigator', null, true), 'CASE_REFERENCE_REQUIRED', 'case reference required');
select is(poc.authorize_evidence_playback(pg_temp.id('during'), gen_random_uuid(), 'safety_investigator', gen_random_uuid(), true), 'CASE_NOT_LINKED', 'case must hold this recording');
select is(poc.authorize_evidence_playback(pg_temp.id('before'), gen_random_uuid(), 'safety_investigator',
          (select case_id from poc.evidence_holds where recording_id = pg_temp.id('before') limit 1), true), 'NOT_PRESERVED', 'no playback before verified preservation');
select is(poc.authorize_evidence_playback(pg_temp.id('during'), gen_random_uuid(), 'safety_investigator', (select case_id from hc), true), 'GRANTED', 'investigator with MFA + case granted');
select is((select count(*)::int from poc.evidence_access_log where recording_id in (pg_temp.id('during'), pg_temp.id('before'))), 6, 'every attempt logged');
select throws_ok('delete from poc.evidence_access_log', 'P0001', null, 'access log is append-only');

select * from finish();
rollback;
