begin;
select plan(22);

-- fixtures -------------------------------------------------------------------
create temp table ids as select
  gen_random_uuid() as s, gen_random_uuid() as r_expired, gen_random_uuid() as r_fresh,
  gen_random_uuid() as r_held, gen_random_uuid() as r_race, gen_random_uuid() as r_late,
  gen_random_uuid() as r_upload, gen_random_uuid() as case_id;

insert into poc.call_recordings(id, session_id, bucket, object_key, status, sha256_hex, expires_at)
select r, s, 'someone-call-recordings-dev',
       format('recordings/2026/12/12/%s/%s.ogg', s, r), st::poc.recording_status, repeat('a',64), exp
from ids, lateral (values
  (r_expired, 'VERIFIED', now() - interval '1 minute'),
  (r_fresh,   'VERIFIED', now() + interval '23 hours'),
  (r_held,    'VERIFIED', now() - interval '1 minute'),
  (r_race,    'VERIFIED', now() - interval '1 minute'),
  (r_late,    'VERIFIED', now() - interval '1 minute'),
  (r_upload,  'RECORDING', now() + interval '1 day')) v(r, st, exp);

-- PII-free object key enforcement -------------------------------------------
select throws_ok(
  $$insert into poc.call_recordings(session_id, bucket, object_key)
    values (gen_random_uuid(), 'b', 'recordings/2026/12/12/priya-sharma@example.com/x.ogg')$$,
  '23514', null, 'object keys containing names/emails are rejected');

-- hold on not-yet-expired recording, before expiry => always wins -------------
select is(poc.place_evidence_hold((select r_held from ids), (select case_id from ids), 'safety shield'),
          'PRESERVATION_PENDING', 'hold before claim moves recording to PRESERVATION_PENDING');

-- claim ------------------------------------------------------------------------
create temp table claimed as select * from poc.claim_cleanup_jobs(100);
select ok(exists(select 1 from claimed where recording_id = (select r_expired from ids)), 'expired recording claimed');
select ok(not exists(select 1 from claimed where recording_id = (select r_fresh from ids)), 'unexpired recording not claimed');
select ok(not exists(select 1 from claimed where recording_id = (select r_held from ids)), 'held recording never claimed');
select ok(not exists(select 1 from claimed where recording_id = (select r_upload from ids)), 'recording still in progress not claimed');
select is((select count(*)::int from poc.claim_cleanup_jobs(100)), 0, 'second concurrent claim gets nothing (no double-claim)');

-- normal deletion path -----------------------------------------------------------
select ok(poc.confirm_deletion((select r_expired from ids), (select lease from claimed where recording_id=(select r_expired from ids))),
          'confirm before delete succeeds with valid lease');
select is(poc.complete_cleanup_job((select r_expired from ids), (select lease from claimed where recording_id=(select r_expired from ids)), true),
          'DELETED', 'deletion completes');
select is((select status::text from poc.call_recordings where id=(select r_expired from ids)), 'DELETED', 'status DELETED');
select ok(exists(select 1 from poc.audit_logs where action='recording.deleted' and resource_id=(select r_expired from ids)), 'deletion audited');

-- wrong lease cannot confirm ------------------------------------------------------
select ok(not poc.confirm_deletion((select r_race from ids), gen_random_uuid()), 'confirm with forged lease refused');

-- RACE A: report arrives after claim but BEFORE confirm => preservation wins -------
select is(poc.place_evidence_hold((select r_race from ids), (select case_id from ids), 'report during claim'),
          'PRESERVATION_PENDING', 'hold during claimed-but-unconfirmed deletion wins');
select ok(not poc.confirm_deletion((select r_race from ids), (select lease from claimed where recording_id=(select r_race from ids))),
          'worker confirm is refused after hold => worker skips R2 delete');
select is(poc.complete_cleanup_job((select r_race from ids), (select lease from claimed where recording_id=(select r_race from ids)), true),
          'STALE_LEASE', 'late completion with voided lease is rejected');

-- RACE B: report arrives AFTER confirm (delete in flight) => honest disclosure -------
select ok(poc.confirm_deletion((select r_late from ids), (select lease from claimed where recording_id=(select r_late from ids))), 'late: confirm ok');
select is(poc.place_evidence_hold((select r_late from ids), (select case_id from ids), 'report during delete'),
          'EVIDENCE_MAY_BE_UNAVAILABLE', 'hold during in-flight delete discloses possible unavailability');
select is(poc.complete_cleanup_job((select r_late from ids), (select lease from claimed where recording_id=(select r_late from ids)), true),
          'DELETED_EVIDENCE_UNAVAILABLE', 'completion records evidence unavailable, not silent DELETED');

-- invariant trigger: cannot force DELETED under hold ----------------------------------
select throws_ok(format($$update poc.call_recordings set status='DELETED' where id=%L$$, (select r_held from ids)),
  'P0001', null, 'DB refuses DELETED while active hold exists and no preserved copy');

-- hold on in-progress recording ---------------------------------------------------------
select is(poc.place_evidence_hold((select r_upload from ids), (select case_id from ids), 'shield mid-call'),
          'HOLD_PENDING_UPLOAD', 'hold during recording is retained until upload');

-- preservation requires hash match ------------------------------------------------------
select is(poc.mark_preserved((select r_held from ids), 'someone-safety-evidence-dev',
            format('evidence/%s/%s.ogg', (select case_id from ids), (select r_held from ids)), repeat('b',64)),
          'HASH_MISMATCH', 'preservation refused on hash mismatch');
select is(poc.mark_preserved((select r_held from ids), 'someone-safety-evidence-dev',
            format('evidence/%s/%s.ogg', (select case_id from ids), (select r_held from ids)), repeat('a',64)),
          'PRESERVED', 'preservation succeeds with verified hash');

select * from finish();
rollback;
