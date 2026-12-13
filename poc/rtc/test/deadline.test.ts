/**
 * End-to-end server-authoritative expiry (PRD §13.4–13.5, D-002 v2):
 *   LiveKit webhooks -> Postgres timer state -> pg_cron (2 s) -> ENDING + durable
 *   termination job -> NOTIFY -> enforcer claims job (lease) -> DeleteRoom (outside any
 *   transaction) -> confirm / fail+retry -> participants disconnected.
 *
 * Requires: local LiveKit (poc/livekit/livekit-dev.yaml), Postgres with pg_cron
 * and poc/sql/*.sql applied. Synthetic audio only.
 */
import { after, before, test } from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import pg from 'pg';
import { dispose } from '@livekit/rtc-node';
import { configFromEnv, createSessionRoom, issueAudioToken, roomNameForSession, roomService, terminateSessionRoom } from '../src/livekit.ts';
import { SyntheticParticipant, waitFor } from '../src/participant.ts';
import { WebhookSink, type ReceivedEvent } from '../src/webhook.ts';

const cfg = configFromEnv();
const sink = new WebhookSink(cfg.apiKey, cfg.apiSecret);
const db = new pg.Pool({ max: 16,
  host: '127.0.0.1', user: process.env.PGUSER ?? 'someone_poc',
  password: process.env.PGPASSWORD ?? 'poc-local-only', database: process.env.PGDATABASE ?? 'someone_poc',
});
const listenDb = new pg.Client({
  host: '127.0.0.1', user: process.env.PGUSER ?? 'someone_poc',
  password: process.env.PGPASSWORD ?? 'poc-local-only', database: process.env.PGDATABASE ?? 'someone_poc',
});
const sessionByRoom = new Map<string, string>();
const present = new Map<string, Set<string>>();
const terminatedAt = new Map<string, number>();
const people: SyntheticParticipant[] = [];
const row = async (sid: string) => (await db.query('select * from poc.sessions where id=$1', [sid])).rows[0];

/** Webhook -> timer state (each join/leave is one idempotent event). */
async function onWebhook(e: ReceivedEvent) {
  const sid = e.room && sessionByRoom.get(e.room);
  if (!sid || !e.identity) return;
  const occurred = new Date(e.createdAt * 1000);
  if (e.event === 'participant_joined') {
    await db.query('select poc.on_connected($1,$2,$3)', [sid, e.id, occurred]);
    // Recording readiness: the media gate itself is exercised in gate.test.ts. Here the
    // backend's EGRESS_ACTIVE signal is simulated once both participants are present.
    const r = await row(sid);
    if (r.participants_present === 2 && !r.recording_ready) await db.query('select poc.on_recording_ready($1,$2,now())', [sid, 'rec-' + sid]);
  } else if (e.event === 'participant_left') {
    await db.query('select poc.on_disconnected($1,$2,$3)', [sid, e.id, occurred]);
  }
}

/** Sessions whose DeleteRoom should fail N times (provider outage simulation). */
const failDeleteRoom = new Map<string, number>();
let enforcing = false;
async function runEnforcer() {
  if (enforcing) return;
  enforcing = true;
  try {
    for (;;) {
      const { rows: jobs } = await db.query(`select * from poc.claim_termination_jobs('local-enforcer', 50, 30)`);
      if (jobs.length === 0) return;
      await Promise.all(jobs.map(async (j) => {
        try {
          const left = failDeleteRoom.get(j.session_id) ?? 0;
          if (left > 0) { failDeleteRoom.set(j.session_id, left - 1); throw new Error('simulated provider 503'); }
          try { await terminateSessionRoom(cfg, j.session_id); } catch (e: any) {
            if (!/not found|does not exist|404/i.test(String(e?.message ?? e))) throw e; // already gone == success
          }
          terminatedAt.set(j.session_id, Date.now());
          await db.query('select poc.confirm_termination($1,$2)', [j.job_id, j.lease_token]);
        } catch (e) {
          await db.query('select poc.fail_termination($1,$2,$3)', [j.job_id, j.lease_token, String((e as Error).message)]);
        }
      }));
    }
  } finally { enforcing = false; }
}

before(async () => {
  await db.query('select 1');
  await listenDb.connect();
  await sink.start();
  sink.onEvent((e) => void onWebhook(e).catch((err) => console.error('webhook handler', err)));
  // Enforcer: woken by the pg_cron sweeper (pg_net -> Edge Function in production).
  await listenDb.query('listen termination_jobs');
  listenDb.on('notification', () => void runEnforcer().catch((err) => console.error('enforcer', err)));
  await db.query(`select cron.unschedule(jobid) from cron.job where jobname='poc-deadline-sweeper'`);
  await db.query(`select cron.schedule('poc-deadline-sweeper', '2 seconds', 'select poc.sweep_due_sessions()')`);
});

after(async () => {
  for (const p of people) await p.disconnect();
  await db.query(`select cron.unschedule(jobid) from cron.job where jobname='poc-deadline-sweeper'`);
  await sink.stop();
  await listenDb.end();
  await db.end();
  await dispose();
});

async function startSession(allowedSeconds: number) {
  const { rows } = await db.query(`insert into poc.sessions(state, allowed_seconds) values ('READY',$1) returning id`, [allowedSeconds]);
  const sid: string = rows[0].id;
  sessionByRoom.set(roomNameForSession(sid), sid);
  await createSessionRoom(cfg, sid);
  const ids = ['c_' + randomUUID(), 'l_' + randomUUID()];
  const c = new SyntheticParticipant('customer'), l = new SyntheticParticipant('listener', 660);
  people.push(c, l);
  await c.connect(cfg.wsUrl, await issueAudioToken(cfg, { sessionId: sid, participantIdentity: ids[0] }));
  await l.connect(cfg.wsUrl, await issueAudioToken(cfg, { sessionId: sid, participantIdentity: ids[1] }));
  await c.publishTone();
  await l.publishTone();
  return { sid, c, l, ids };
}


test('session is terminated server-side at its deadline without any client cooperation', async (t) => {
  const { sid, c, l } = await startSession(8);
  // wait until timer is ACTIVE (both joined via webhooks)
  const t0 = Date.now();
  while ((await row(sid)).state !== 'ACTIVE') { if (Date.now() - t0 > 10000) throw new Error('never ACTIVE'); await new Promise((r) => setTimeout(r, 50)); }
  const { deadline_at } = await row(sid);
  // Clients do nothing: no local timer, no voluntary disconnect.
  await waitFor(() => c.disconnectedAt !== undefined && l.disconnectedAt !== undefined, 20000, 'server-side disconnect');
  const lateMs = Math.max(c.disconnectedAt!, l.disconnectedAt!) - new Date(deadline_at).getTime();
  t.diagnostic(`deadline_at=${new Date(deadline_at).toISOString()} disconnect lateness=${lateMs} ms (pg_cron cadence 2 s)`);
  assert.ok(lateMs >= -50, 'never terminated before deadline');
  assert.ok(lateMs <= 3000, `terminated within 3 s of deadline (was ${lateMs} ms)`);
  await waitFor(() => terminatedAt.has(sid), 5000, 'enforcer ran');
  await new Promise((r) => setTimeout(r, 300));
  const done = await row(sid);
  assert.equal(done.state, 'COMPLETED');
  assert.equal(done.termination_reason, 'ALLOWED_TIME_ELAPSED');
  assert.equal(done.delivered_seconds, 8, 'delivered seconds capped at allowed');
  assert.ok(done.termination_requested_at && done.termination_confirmed_at, 'requested and confirmed timestamps recorded');
});

test('disconnect pauses delivered time; reconnect resumes and extends deadline', async (t) => {
  const allowed = 8;
  const { sid, c, l, ids } = await startSession(allowed);
  const t0 = Date.now();
  while ((await row(sid)).state !== 'ACTIVE') { if (Date.now() - t0 > 10000) throw new Error('never ACTIVE'); await new Promise((r) => setTimeout(r, 50)); }
  const activeAt = Date.now();
  await new Promise((r) => setTimeout(r, 3000));
  await c.disconnect(); // customer drops (e.g. network loss)
  const t1 = Date.now();
  while ((await row(sid)).state !== 'RECONNECTING') { if (Date.now() - t1 > 10000) throw new Error('never RECONNECTING'); await new Promise((r) => setTimeout(r, 50)); }
  const paused = await row(sid);
  t.diagnostic(`paused with delivered=${paused.delivered_seconds}s grace_deadline=${paused.grace_deadline_at.toISOString()}`);
  assert.ok(paused.delivered_seconds >= 2 && paused.delivered_seconds <= 4);
  await new Promise((r) => setTimeout(r, 4000)); // 4 s outage — not billable
  const c2 = new SyntheticParticipant('customer-rejoin');
  people.push(c2);
  await c2.connect(cfg.wsUrl, await issueAudioToken(cfg, { sessionId: sid, participantIdentity: ids[0] }));
  await c2.publishTone();
  await waitFor(() => c2.disconnectedAt !== undefined && l.disconnectedAt !== undefined, 25000, 'server-side disconnect after resume');
  const wallS = (Math.max(c2.disconnectedAt!, l.disconnectedAt!) - activeAt) / 1000;
  await waitFor(() => terminatedAt.has(sid), 5000, 'enforcer ran');
  await new Promise((r) => setTimeout(r, 300));
  const done = await row(sid);
  t.diagnostic(`wall clock from ACTIVE to termination=${wallS.toFixed(1)} s; delivered=${done.delivered_seconds}s; total_reconnect=${done.total_reconnect_seconds}s`);
  assert.equal(done.state, 'COMPLETED');
  assert.equal(done.delivered_seconds, allowed, 'customer receives full allowed time');
  assert.ok(wallS >= allowed + 3.5, 'outage time was not counted against the customer');
  assert.ok(done.total_reconnect_seconds >= 4 && done.total_reconnect_seconds <= 6);
  const segs = (await db.query('select count(*)::int n from poc.session_segments where session_id=$1', [sid])).rows[0].n;
  assert.equal(segs, 2, 'two connected segments recorded');
});

test('duplicate / replayed webhook does not double-open a segment', async () => {
  const { rows } = await db.query(`insert into poc.sessions(state, allowed_seconds) values ('READY',60) returning id`);
  const sid = rows[0].id;
  const evId = `EV_replay_${randomUUID()}`; // provider event ids are globally unique
  await db.query('select poc.on_connected($1,$2,now())', [sid, evId]);
  await db.query('select poc.on_connected($1,$2,now())', [sid, evId]);
  assert.equal((await row(sid)).participants_present, 1, 'replayed join not double-counted');
  await db.query(`update poc.sessions set state='CANCELLED' where id=$1`, [sid]);
});

test('provider outage: DeleteRoom fails twice, durable job retries with backoff and still terminates', async (t) => {
  const { sid, c, l } = await startSession(6);
  failDeleteRoom.set(sid, 2);
  const t0 = Date.now();
  while ((await row(sid)).state !== 'ACTIVE') { if (Date.now() - t0 > 10000) throw new Error('never ACTIVE'); await new Promise((r) => setTimeout(r, 50)); }
  const { deadline_at } = await row(sid);
  await waitFor(() => c.disconnectedAt !== undefined && l.disconnectedAt !== undefined, 30000, 'disconnect after retries');
  const lateMs = Math.max(c.disconnectedAt!, l.disconnectedAt!) - new Date(deadline_at).getTime();
  await waitFor(() => terminatedAt.has(sid), 5000, 'confirmed');
  await new Promise((r) => setTimeout(r, 300));
  const done = await row(sid);
  const job = (await db.query('select * from poc.termination_jobs where session_id=$1', [sid])).rows[0];
  t.diagnostic(`2 injected failures -> terminated ${lateMs} ms after deadline in ${job.attempts} attempts`);
  assert.equal(job.status, 'CONFIRMED');
  assert.equal(job.attempts, 3);
  assert.equal(done.state, 'COMPLETED');
  assert.equal(done.delivered_seconds, 6, 'billing unaffected by late termination');
  assert.ok(lateMs < 10000, 'not an incident (>10 s)');
});

test('reconciliation: a room still listed for a COMPLETED session is deleted', async () => {
  const { rows } = await db.query(`insert into poc.sessions(state, allowed_seconds) values ('COMPLETED',60) returning id`);
  const sid = rows[0].id;
  await createSessionRoom(cfg, sid); // orphan, e.g. recreated by a stale client before DeleteRoom
  const live = (await roomService(cfg).listRooms()).map((r) => r.name).filter((n) => n.startsWith('session_')).map((n) => n.slice(8));
  const n = (await db.query('select poc.reconcile_terminations($1::uuid[]) n', [live])).rows[0].n;
  assert.ok(n >= 1);
  await runEnforcer();
  const still = (await roomService(cfg).listRooms()).some((r) => r.name === roomNameForSession(sid));
  assert.equal(still, false, 'orphan room removed');
});

test('local lateness distribution: 200 sessions, staggered deadlines (NOT the hosted acceptance test)', { timeout: 180_000 }, async (t) => {
  const N = 200;
  const sids: string[] = [];
  for (let i = 0; i < N; i++) {
    const allowed = 5 + (i % 40); // deadlines spread over 5-44 s (rooms' emptyTimeout is 60 s)
    const { rows } = await db.query(`insert into poc.sessions(state, allowed_seconds) values ('READY',$1) returning id`, [allowed]);
    const sid = rows[0].id; sids.push(sid);
    await createSessionRoom(cfg, sid);
    // presence + recording readiness via the same SQL entry points the webhooks use
    await db.query(`select poc.on_connected($1, $2, now()), poc.on_connected($1, $3, now()), poc.on_recording_ready($1, $4, now())`,
      [sid, 'a-' + sid, 'b-' + sid, 'r-' + sid]);
  }
  await waitFor(() => sids.every((s) => terminatedAt.has(s)), 120_000, 'all 200 terminated', 250);
  const { rows } = await db.query(
    `select id, termination_requested_at, termination_confirmed_at, state,
            extract(epoch from (select connected_at from poc.session_segments g where g.session_id = s.id order by connected_at limit 1)) * 1000
              + allowed_seconds * 1000 as deadline_ms
       from poc.sessions s where id = any($1)`, [sids]);
  const late = rows.map((r) => terminatedAt.get(r.id)! - Number(r.deadline_ms)).sort((a, b) => a - b);
  const pct = (p: number) => late[Math.min(late.length - 1, Math.ceil((p / 100) * late.length) - 1)];
  const stats = { n: late.length, minMs: late[0], p50Ms: pct(50), p95Ms: pct(95), p99Ms: pct(99), maxMs: late.at(-1), over10s: late.filter((x) => x > 10000).length, early: late.filter((x) => x < -50).length };
  t.diagnostic(JSON.stringify(stats));
  try { (await import('node:fs')).writeFileSync(new URL('../../results/deadline-200-local.json', import.meta.url), JSON.stringify(stats, null, 2)); } catch { /* optional */ }
  assert.ok(rows.every((r) => r.state === 'COMPLETED'));
  assert.equal(stats.early, 0, 'never terminated before the deadline');
  const live = (await roomService(cfg).listRooms()).map((r) => r.name);
  assert.ok(sids.every((s) => !live.includes(roomNameForSession(s))), 'every room is gone');
});
