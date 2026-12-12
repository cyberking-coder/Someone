/**
 * Concurrency stress for the recording deletion vs. evidence-preservation race
 * (PRD §14.9 "Report during deletion race") using real concurrent Postgres
 * connections. Invariant checked: a recording with an active hold is never
 * reported DELETED, and every hold placed before deletion confirmation results in
 * a non-deleted recording.
 */
import { after, before, test } from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import pg from 'pg';

const pool = new pg.Pool({
  host: '127.0.0.1', user: process.env.PGUSER ?? 'someone_poc',
  password: process.env.PGPASSWORD ?? 'poc-local-only', database: process.env.PGDATABASE ?? 'someone_poc',
  max: 12,
});
before(async () => { await pool.query('select 1'); });
after(async () => { await pool.end(); });

async function seed(n: number): Promise<string[]> {
  const ids: string[] = [];
  for (let i = 0; i < n; i++) {
    const s = randomUUID(), r = randomUUID();
    await pool.query(
      `insert into poc.call_recordings(id, session_id, bucket, object_key, status, sha256_hex, expires_at)
       values ($1,$2,'someone-call-recordings-dev',$3,'VERIFIED',repeat('a',64), now() - interval '1 second')`,
      [r, s, `recordings/2026/12/12/${s}/${r}.ogg`],
    );
    ids.push(r);
  }
  return ids;
}

test('4 concurrent cleanup workers never claim the same recording twice', async () => {
  await seed(200);
  const results = await Promise.all([0, 1, 2, 3].map(() => pool.query('select * from poc.claim_cleanup_jobs(500)')));
  const all = results.flatMap((r) => r.rows.map((x) => x.recording_id));
  assert.equal(new Set(all).size, all.length, 'no duplicate claims across workers');
  // release for next test
  await pool.query(`update poc.call_recordings set status='VERIFIED', deletion_lease=null, deletion_claimed_at=null where status='DELETION_PENDING'`);
});

test('300 randomised races: worker (claim→confirm→delete→complete) vs Safety Shield hold', async (t) => {
  const ids = await seed(300);
  const fakeR2 = new Set<string>(ids); // objects "in R2"
  const holdResult = new Map<string, string>();

  const worker = async () => {
    for (;;) {
      const { rows } = await pool.query('select * from poc.claim_cleanup_jobs(10)');
      if (rows.length === 0) return;
      await Promise.all(rows.map(async (j) => {
        await new Promise((r) => setTimeout(r, Math.random() * 5));
        const ok = (await pool.query('select poc.confirm_deletion($1,$2) ok', [j.recording_id, j.lease])).rows[0].ok;
        if (!ok) return; // hold won: skip R2 delete
        await new Promise((r) => setTimeout(r, Math.random() * 5)); // R2 latency
        fakeR2.delete(j.recording_id);
        await pool.query('select poc.complete_cleanup_job($1,$2,true)', [j.recording_id, j.lease]);
      }));
    }
  };
  const reporter = async () => {
    for (const id of ids.filter((_, i) => i % 3 === 0)) {
      await new Promise((r) => setTimeout(r, Math.random() * 2));
      const res = (await pool.query('select poc.place_evidence_hold($1,$2,$3) r', [id, randomUUID(), 'race'])).rows[0].r;
      holdResult.set(id, res);
    }
  };
  await Promise.all([worker(), worker(), worker(), reporter()]);

  const { rows } = await pool.query(
    `select r.id, r.status::text, exists(select 1 from poc.evidence_holds h where h.recording_id=r.id and h.active) held
       from poc.call_recordings r where r.id = any($1)`, [ids]);
  const counts: Record<string, number> = {};
  for (const r of rows) {
    counts[r.status] = (counts[r.status] ?? 0) + 1;
    const hr = holdResult.get(r.id);
    // Core invariant: deletion may never be recorded while a hold was already active.
    // (A hold placed AFTER deletion completed is legitimate and must say EVIDENCE_UNAVAILABLE.)
    if (r.held && r.status === 'DELETED') {
      const audit = (await pool.query(
        `select action from poc.audit_logs where resource_id=$1 and action in ('recording.deleted','evidence.hold_placed') order by id`,
        [r.id])).rows.map((x) => x.action);
      assert.deepEqual(audit, ['recording.deleted', 'evidence.hold_placed'], `deletion must precede hold for ${r.id}`);
      assert.equal(hr, 'EVIDENCE_UNAVAILABLE', 'late hold must be told evidence is unavailable');
    }
    if (hr === 'PRESERVATION_PENDING') {
      assert.ok(fakeR2.has(r.id), `hold reported PRESERVATION_PENDING so object must still exist (${r.id})`);
      assert.equal(r.status, 'PRESERVATION_PENDING');
    }
    if (hr === 'EVIDENCE_MAY_BE_UNAVAILABLE') {
      // delete was in flight; completion must record FAILED (evidence lost), never plain DELETED
      assert.equal(r.status, 'FAILED', 'in-flight deletion under late hold recorded honestly as FAILED');
    }
    if (hr === 'EVIDENCE_UNAVAILABLE') assert.ok(['DELETED', 'FAILED'].includes(r.status));
    // Truthfulness: whenever a reporter was told evidence is safe, the object exists.
    if (hr === 'PRESERVATION_PENDING' || hr === 'ALREADY_HELD') assert.ok(fakeR2.has(r.id));
    if (!r.held && !hr) assert.equal(r.status, 'DELETED', 'unheld expired recordings are deleted');
  }
  const outcomes: Record<string, number> = {};
  for (const v of holdResult.values()) outcomes[v] = (outcomes[v] ?? 0) + 1;
  t.diagnostic(`final statuses ${JSON.stringify(counts)}; hold outcomes ${JSON.stringify(outcomes)}`);
});
