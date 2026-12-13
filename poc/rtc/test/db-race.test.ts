/**
 * D-005 randomized race test: real concurrent Postgres connections against the v2
 * claim -> confirm -> delete -> verify -> complete protocol, with:
 *   - 6 concurrent cleanup workers using short leases (claim 1 s, commit 2 s)
 *   - workers that crash after claim / after commit / after delete-before-complete
 *   - stale workers that stall past their lease and then try to continue
 *   - R2 delete failures (definitive error) and HEAD verification
 *   - concurrent atomic safety reports (report + hold in one transaction)
 * A simulated R2 (in-memory set) records which objects exist and every delete issued.
 *
 * Modelled assumption (to be verified on hosted Cloudflare, see RECORDING_LIFECYCLE.md):
 * a worker invocation cannot outlive WORKER_LIFETIME_MS, and the commit lease exceeds it.
 * The simulation enforces this by abandoning a job that has exceeded its lifetime.
 *
 * RACES defaults to 10,000; set RACES=1000 for a quick run.
 */
import { after, before, test } from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import pg from 'pg';

const RACES = Number(process.env.RACES ?? 10000);
const CLAIM_LEASE_S = 1;
const COMMIT_LEASE_S = 2;
const WORKER_LIFETIME_MS = 1500; // < COMMIT_LEASE_S

const pool = new pg.Pool({
  host: '127.0.0.1', user: process.env.PGUSER ?? 'someone_poc',
  password: process.env.PGPASSWORD ?? 'poc-local-only', database: process.env.PGDATABASE ?? 'someone_poc',
  max: 20,
});
before(async () => { await pool.query('select 1'); });
after(async () => { await pool.end(); });

const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));
const q1 = async (sql: string, args: unknown[]) => (await pool.query(sql, args)).rows[0];

async function seed(n: number) {
  const tag = randomUUID();
  // Keep earlier rows out of this run.
  // Retire rows left by earlier (possibly aborted) runs, including leased ones, so only this run's rows are claimable.
  await pool.query(`update poc.call_recordings set expires_at = now() + interval '10 years' where status in ('UPLOADED','VERIFIED')`);
  await pool.query(`update poc.call_recordings set lease_expires_at = now() + interval '10 years'
                     where status in ('DELETION_CLAIMED','DELETION_COMMITTED')`);
  const { rows } = await pool.query(
    `insert into poc.call_recordings(id, session_id, bucket, object_key, status, sha256_hex, expires_at)
     select r, s, 'someone-call-recordings-dev', format('recordings/2026/12/13/%s/%s.ogg', s, r), 'VERIFIED', repeat('a',64),
            now() - interval '1 second'
       from (select gen_random_uuid() r, gen_random_uuid() s from generate_series(1, $1)) x
     returning id, session_id`, [n]);
  return { tag, rows: rows as { id: string; session_id: string }[] };
}

test('4 concurrent claims never hand out the same recording twice', async () => {
  const { rows } = await seed(400);
  const res = await Promise.all([0, 1, 2, 3].map((i) => pool.query('select * from poc.claim_cleanup_jobs($1, 500, 60)', ['w' + i])));
  const all = res.flatMap((r) => r.rows.map((x) => x.recording_id));
  assert.equal(new Set(all).size, all.length, 'no duplicate claims');
  assert.equal(all.length, rows.length, 'all claimed exactly once');
  // retire these rows so they don't interfere
  await pool.query(`update poc.call_recordings set lease_expires_at = now() + interval '10 years' where id = any($1)`, [rows.map((r) => r.id)]);
});

test(`${RACES} randomized races: cleanup workers (crashing, stalling, failing) vs safety reports`, { timeout: 30 * 60_000 }, async (t) => {
  const { rows } = await seed(RACES);
  const ids = rows.map((r) => r.id);
  const r2 = new Set(ids);
  const deletes: { id: string; fence: string }[] = [];
  const stats: Record<string, number> = {};
  const bump = (k: string) => { stats[k] = (stats[k] ?? 0) + 1; };
  const reportOutcome = new Map<string, string>();
  let confirmCalls = 0, completeCalls = 0;

  const worker = async (name: string) => {
    let idle = 0;
    while (idle < 30) {
      const { rows: jobs } = await pool.query('select * from poc.claim_cleanup_jobs($1, 25, $2)', [name, CLAIM_LEASE_S]);
      if (jobs.length === 0) { idle++; await sleep(100); continue; }
      idle = 0;
      await Promise.all(jobs.map(async (j) => {
        const born = Date.now();
        const alive = () => Date.now() - born < WORKER_LIFETIME_MS; // platform kills the invocation after this
        const fence = String(j.fence);
        if (!r2.has(j.recording_id) && !ids.includes(j.recording_id)) throw new Error('claimed a row outside this run');
        const dice = Math.random();
        bump('phase.' + j.phase);
        if (j.phase === 'DELETE' && process.env.MUTANT === 'skip-confirm' && dice < 0.05) {
          // negative control: a buggy worker deletes without committing
          r2.delete(j.recording_id); deletes.push({ id: j.recording_id, fence }); bump('mutant.deleteWithoutCommit'); return;
        }
        if (j.phase === 'DELETE') {
          if (dice < 0.03) { bump('crash.afterClaim'); return; }
          if (dice < 0.05) { bump('stall.beforeConfirm'); await sleep(CLAIM_LEASE_S * 1000 + 300 + Math.random() * 500); }
          else await sleep(Math.random() * 5);
          confirmCalls++;
          const c = (await q1('select poc.confirm_deletion($1,$2,$3,$4) r', [j.recording_id, fence, name, COMMIT_LEASE_S])).r;
          bump('confirm.' + c);
          if (c !== 'COMMITTED') return;
          if (dice > 0.97) { bump('crash.afterCommit'); return; }
        }
        // DELETE (committed) or RESUME: issue delete; VERIFY_ONLY: never delete.
        let deleteFailed = false;
        if (j.phase !== 'VERIFY_ONLY') {
          await sleep(Math.random() * 5); // R2 latency
          if (!alive()) { bump('killed.beforeDelete'); return; }
          if (Math.random() < 0.03) { deleteFailed = true; bump('r2.deleteError'); }
          else { r2.delete(j.recording_id); deletes.push({ id: j.recording_id, fence }); }
          if (Math.random() < 0.02) { bump('crash.afterDelete'); return; }
        }
        const present = r2.has(j.recording_id); // HEAD after a definitive response
        completeCalls++;
        const res = (await q1('select poc.complete_cleanup_job($1,$2,$3,$4,$5) r',
          [j.recording_id, fence, present, deleteFailed ? 'simulated 500' : null, name])).r;
        bump('complete.' + res);
      }));
    }
  };

  const reporter = async () => {
    const me = randomUUID();
    const targets = rows.filter(() => Math.random() < 0.3);
    for (const r of targets) {
      if (Math.random() < 0.5) await sleep(Math.random() * 3);
      const key = `race-${me}-${r.id}`;
      const out = await q1('select poc.create_safety_report($1,$2,$3,$4) r', [r.session_id, me, 'race', key]);
      if (!reportOutcome.has(r.id)) reportOutcome.set(r.id, out.r.holds[0].outcome);
      if (Math.random() < 0.05) { // duplicate submission
        const again = await q1('select poc.create_safety_report($1,$2,$3,$4) r', [r.session_id, me, 'race', key]).catch((e) => ({ err: e.message }));
        bump(again.err ? 'report.keyReuseRefused' : 'report.replayed');
      }
    }
  };

  const t0 = Date.now();
  await Promise.all([...Array.from({ length: 6 }, (_, i) => worker('worker-' + i)), reporter(), reporter()]);
  const elapsedS = (Date.now() - t0) / 1000;

  // ---- invariants -------------------------------------------------------------------
  const { rows: fin } = await pool.query(
    `select r.id, r.status::text status,
            (select h.outcome from poc.evidence_holds h where h.recording_id = r.id and h.active order by h.created_at limit 1) hold_outcome
       from poc.call_recordings r where r.id = any($1)`, [ids]);
  const final: Record<string, number> = {};
  for (const r of fin) {
    final[r.status] = (final[r.status] ?? 0) + 1;
    assert.ok(['DELETED', 'PRESERVATION_PENDING'].includes(r.status), `${r.id} drained to a terminal state, got ${r.status}`);
    if (r.status === 'DELETED') assert.ok(!r2.has(r.id), 'DELETED => object absent');
    if (r.status === 'PRESERVATION_PENDING') assert.ok(r2.has(r.id), 'PRESERVATION_PENDING => object present');
    if (r.hold_outcome === 'EVIDENCE_UNAVAILABLE') assert.ok(!r2.has(r.id));
    if (r.hold_outcome === 'PRESERVATION_PENDING') assert.ok(r2.has(r.id), 'reporter told evidence is safe => object exists');
    if (r.hold_outcome) assert.notEqual(r.hold_outcome, 'EVIDENCE_MAY_BE_UNAVAILABLE', 'every uncertain hold was resolved');
    if (reportOutcome.get(r.id) === 'PRESERVATION_PENDING') assert.equal(r.status, 'PRESERVATION_PENDING', 'report that won stays preserved');
  }
  // Every delete issued was authorised: its fence is either the committing fence or a RESUME
  // reclaim of a committed row; and no hold preceded the commit.
  const { rows: bad } = await pool.query(
    `with d as (select * from unnest($1::uuid[], $2::bigint[]) as d(id, fence)),
          c as (select resource_id id, min(id) commit_audit from poc.audit_logs where action = 'cleanup.committed' and resource_id = any($1::uuid[]) group by 1)
     select d.id, d.fence from d left join c using (id)
      where c.id is null
         or not exists (select 1 from poc.audit_logs a where a.resource_id = d.id and (a.detail->>'fence')::bigint = d.fence
                          and (a.action = 'cleanup.committed' or (a.action = 'cleanup.claimed' and a.detail->>'phase' = 'RESUME')))
         or exists (select 1 from poc.audit_logs h where h.resource_id = d.id and h.action = 'evidence.hold_placed' and h.id < c.commit_audit)`,
    [deletes.map((d) => d.id), deletes.map((d) => d.fence)]);
  assert.equal(bad.length, 0, 'no R2 delete without a fenced commit, and no commit after a hold');
  // Every attempt audited.
  const { rows: [aud] } = await pool.query(
    `select count(*) filter (where action in ('cleanup.committed','cleanup.confirm_rejected'))::int confirms,
            count(*) filter (where action in ('recording.deleted','recording.deleted_before_hold_applied','cleanup.aborted_for_hold',
                                              'cleanup.delete_failed','cleanup.complete_rejected'))::int completes
       from poc.audit_logs where resource_id = any($1)`, [ids]);
  t.diagnostic(JSON.stringify({ confirmCalls, completeCalls, aud, stats }));
  assert.equal(aud.confirms, confirmCalls, 'every confirm attempt audited');
  assert.equal(aud.completes, completeCalls, 'every complete attempt audited');
  // The adversarial paths were actually exercised.
  for (const k of ['crash.afterClaim', 'crash.afterCommit', 'crash.afterDelete', 'r2.deleteError', 'phase.RESUME', 'confirm.STALE_FENCE']) {
    assert.ok((stats[k] ?? 0) > 0, `scenario exercised: ${k}`);
  }
  const holds: Record<string, number> = {};
  for (const v of reportOutcome.values()) holds[v] = (holds[v] ?? 0) + 1;
  const summary = { races: RACES, elapsedS, finalStatuses: final, initialReportOutcomes: holds, deletesIssued: deletes.length, stats };
  t.diagnostic(JSON.stringify(summary));
  try { (await import('node:fs')).writeFileSync(new URL('../../results/recording-race-report.json', import.meta.url), JSON.stringify(summary, null, 2)); } catch { /* optional */ }
});

test('D-007 nonce store: 64 concurrent consumers of one nonce -> exactly one succeeds (x50)', async () => {
  for (let round = 0; round < 50; round++) {
    const nonce = randomUUID();
    const res = await Promise.all(Array.from({ length: 64 }, () =>
      pool.query('select poc.consume_request_nonce($1,$2) ok', ['test-race', nonce]).then((r) => r.rows[0].ok as boolean)));
    assert.equal(res.filter(Boolean).length, 1, `round ${round}: exactly one winner`);
  }
});
