/**
 * End-to-end server-authoritative expiry (PRD §13.4–13.5):
 *   LiveKit webhooks -> Postgres timer state -> pg_cron (2 s) claim -> NOTIFY ->
 *   enforcer -> DeleteRoom -> participants disconnected -> reconciliation.
 *
 * Requires: local LiveKit (poc/livekit/livekit-dev.yaml), Postgres with pg_cron
 * and poc/sql/*.sql applied. Synthetic audio only.
 */
import { after, before, test } from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import pg from 'pg';
import { dispose } from '@livekit/rtc-node';
import { configFromEnv, createSessionRoom, issueAudioToken, roomNameForSession, terminateSessionRoom } from '../src/livekit.ts';
import { SyntheticParticipant, waitFor } from '../src/participant.ts';
import { WebhookSink, type ReceivedEvent } from '../src/webhook.ts';

const cfg = configFromEnv();
const sink = new WebhookSink(cfg.apiKey, cfg.apiSecret);
const db = new pg.Client({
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

/** Webhook -> timer state. Both participants present (+ recording ready) opens a segment. */
async function onWebhook(e: ReceivedEvent) {
  const sid = e.room && sessionByRoom.get(e.room);
  if (!sid || !e.identity) return;
  const set = present.get(sid) ?? new Set();
  present.set(sid, set);
  const occurred = new Date(e.createdAt * 1000);
  if (e.event === 'participant_joined') {
    set.add(e.identity);
    // Recording readiness is asserted true here; Egress gating is exercised in egress.test.ts.
    if (set.size === 2) await db.query('select poc.on_connected($1,$2,$3)', [sid, e.id, occurred]);
  } else if (e.event === 'participant_left') {
    const wasBoth = set.size === 2;
    set.delete(e.identity);
    if (wasBoth) await db.query('select poc.on_disconnected($1,$2,$3)', [sid, e.id, occurred]);
  }
}

before(async () => {
  await db.connect();
  await listenDb.connect();
  await sink.start();
  sink.onEvent((e) => void onWebhook(e).catch((err) => console.error('webhook handler', err)));
  // Enforcer: reacts to pg_cron claims.
  await listenDb.query('listen session_deadline');
  listenDb.on('notification', async (n) => {
    const { session_id } = JSON.parse(n.payload!);
    try {
      await terminateSessionRoom(cfg, session_id);
    } catch { /* room may already be gone; reconciliation still runs */ }
    terminatedAt.set(session_id, Date.now());
    await db.query('select poc.complete_session($1)', [session_id]);
  });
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

const row = async (sid: string) => (await db.query('select * from poc.sessions where id=$1', [sid])).rows[0];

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
  t.diagnostic(`wall clock from ACTIVE to termination=${wallS.toFixed(1)} s; delivered=${done.delivered_seconds}s; grace_used=${done.grace_used_seconds}s`);
  assert.equal(done.state, 'COMPLETED');
  assert.equal(done.delivered_seconds, allowed, 'customer receives full allowed time');
  assert.ok(wallS >= allowed + 3.5, 'outage time was not counted against the customer');
  assert.ok(done.grace_used_seconds >= 4 && done.grace_used_seconds <= 6);
  const segs = (await db.query('select count(*)::int n from poc.session_segments where session_id=$1', [sid])).rows[0].n;
  assert.equal(segs, 2, 'two connected segments recorded');
});

test('duplicate / replayed webhook does not double-open a segment', async () => {
  const { rows } = await db.query(`insert into poc.sessions(state, allowed_seconds) values ('READY',60) returning id`);
  const sid = rows[0].id;
  const evId = `EV_replay_${randomUUID()}`; // provider event ids are globally unique
  await db.query('select poc.on_connected($1,$2,now())', [sid, evId]);
  await db.query('select poc.on_connected($1,$2,now())', [sid, evId]);
  const n = (await db.query('select count(*)::int n from poc.session_segments where session_id=$1', [sid])).rows[0].n;
  assert.equal(n, 1);
  await db.query(`update poc.sessions set state='CANCELLED' where id=$1`, [sid]);
});
