/**
 * LiveKit audio feasibility tests (PRD §13.1–13.3). Requires a local LiveKit
 * server started with poc/livekit/livekit-dev.yaml. Synthetic audio only.
 */
import { after, before, test } from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { AccessToken } from 'livekit-server-sdk';
import { dispose } from '@livekit/rtc-node';
import {
  configFromEnv,
  createSessionRoom,
  issueAudioToken,
  roomNameForSession,
  terminateSessionRoom,
} from '../src/livekit.ts';
import { SyntheticParticipant, waitFor } from '../src/participant.ts';
import { WebhookSink } from '../src/webhook.ts';

const cfg = configFromEnv();
const sink = new WebhookSink(cfg.apiKey, cfg.apiSecret);
const opened: SyntheticParticipant[] = [];
const mk = (label: string, hz?: number) => {
  const p = new SyntheticParticipant(label, hz);
  opened.push(p);
  return p;
};

before(() => sink.start());
after(async () => {
  for (const p of opened) await p.disconnect();
  await sink.stop();
  await dispose();
});

function decode(jwt: string): any {
  return JSON.parse(Buffer.from(jwt.split('.')[1], 'base64url').toString());
}

test('token is short-lived, room-scoped, audio-only, no admin/data/record', async () => {
  const sessionId = randomUUID();
  const claims = decode(await issueAudioToken(cfg, { sessionId, participantIdentity: 'p_' + randomUUID() }));
  assert.ok(claims.exp - claims.nbf <= 120, 'ttl <= 120s');
  assert.equal(claims.video.room, roomNameForSession(sessionId));
  assert.equal(claims.video.roomJoin, true);
  assert.deepEqual(claims.video.canPublishSources, ['microphone']);
  assert.equal(claims.video.canPublishData, false);
  assert.ok(!claims.video.roomAdmin && !claims.video.roomCreate && !claims.video.roomRecord && !claims.video.roomList);
  assert.equal(claims.name ?? '', '', 'no display name (PII) sent to RTC provider');
  await assert.rejects(issueAudioToken(cfg, { sessionId, participantIdentity: 'x', ttlSeconds: 3600 }), /exceeds policy/);
});

test('joining a room the backend has not created is refused (no auto-create)', async () => {
  const sessionId = randomUUID();
  const p = mk('orphan');
  const token = await issueAudioToken(cfg, { sessionId, participantIdentity: 'p_' + randomUUID() });
  await assert.rejects(p.connect(cfg.wsUrl, token));
});

// NOTE: LiveKit validates JWTs with a fixed 60 s leeway (livekit/protocol auth/verifier.go),
// so a token is usable for TTL + 60 s. Mitigation: rooms are deleted at session end and
// auto_create is off, so a still-valid token cannot re-open a finished session (asserted below).
test('forged-secret and expired tokens are refused (expiry honoured after TTL + 60 s leeway)', async (t) => {
  const sessionId = randomUUID();
  await createSessionRoom(cfg, sessionId);
  const forged = new AccessToken(cfg.apiKey, 'not-the-real-secret-not-the-real-secret', { identity: 'evil', ttl: 60 });
  forged.addGrant({ room: roomNameForSession(sessionId), roomJoin: true });
  await assert.rejects(mk('forged').connect(cfg.wsUrl, await forged.toJwt()));

  const expiring = await issueAudioToken(cfg, { sessionId, participantIdentity: 'p_' + randomUUID(), ttlSeconds: 1 });
  await new Promise((r) => setTimeout(r, 2500));
  let acceptedWithinLeeway = true;
  try { const p = mk('within-leeway'); await p.connect(cfg.wsUrl, expiring); await p.disconnect(); } catch { acceptedWithinLeeway = false; }
  t.diagnostic(`token 1.5 s past exp accepted within leeway: ${acceptedWithinLeeway}`);
  await new Promise((r) => setTimeout(r, 60000));
  await assert.rejects(mk('expired').connect(cfg.wsUrl, expiring), 'token past TTL + leeway refused');
  await terminateSessionRoom(cfg, sessionId);
});

test('1:1 audio: both participants exchange audio; 3rd participant refused; video and data refused; webhooks signed', async (t) => {
  const sessionId = randomUUID();
  const room = roomNameForSession(sessionId);
  await createSessionRoom(cfg, sessionId);
  const custId = 'c_' + randomUUID();
  const lisId = 'l_' + randomUUID();
  const customer = mk('customer', 440);
  const listener = mk('listener', 660);

  const t0 = Date.now();
  await customer.connect(cfg.wsUrl, await issueAudioToken(cfg, { sessionId, participantIdentity: custId }));
  await listener.connect(cfg.wsUrl, await issueAudioToken(cfg, { sessionId, participantIdentity: lisId }));
  const joinMs = Date.now() - t0;
  await customer.publishTone();
  await listener.publishTone();
  await waitFor(() => customer.subscribedRemoteAudioCount() === 1 && listener.subscribedRemoteAudioCount() === 1, 10000, 'mutual audio subscription');
  t.diagnostic(`both joined in ${joinMs} ms; mutual audio subscription established in ${Date.now() - t0} ms`);
  assert.deepEqual(customer.remoteIdentities(), [lisId]);

  // third participant (e.g. leaked token for a different identity) is refused: maxParticipants=2
  const intruder = mk('intruder');
  await assert.rejects(intruder.connect(cfg.wsUrl, await issueAudioToken(cfg, { sessionId, participantIdentity: 'x_' + randomUUID() })));

  // camera publish refused by canPublishSources
  await assert.rejects(
    Promise.race([customer.tryPublishVideo(), new Promise((_, rej) => setTimeout(() => rej(new Error('publish timed out (not accepted)')), 8000))]),
  );
  // data channel publish refused by canPublishData=false
  let dataRefused = false;
  try {
    await customer.tryPublishData();
  } catch {
    dataRefused = true;
  }
  await new Promise((r) => setTimeout(r, 1500));
  assert.equal(listener.dataReceived, 0, 'peer must never receive data from a canPublishData=false participant');
  t.diagnostic(`data publish: SDK call ${dataRefused ? 'rejected' : 'returned'}; peer received ${listener.dataReceived} packets`);

  await waitFor(() => sink.forRoom(room).filter((e) => e.event === 'participant_joined').length >= 2, 10000, 'participant_joined webhooks');
  const kinds = new Set(sink.forRoom(room).map((e) => e.event));
  assert.ok(kinds.has('room_started') && kinds.has('track_published'), `webhook kinds: ${[...kinds]}`);
  assert.equal(sink.rejected.length, 0, 'all webhooks passed signature verification');
  assert.ok(sink.forRoom(room).every((e) => e.id && e.createdAt > 0), 'every event has id + provider timestamp');

  // server-authoritative termination: deleting the room disconnects both
  const tDel = Date.now();
  await terminateSessionRoom(cfg, sessionId);
  await waitFor(() => customer.disconnectedAt !== undefined && listener.disconnectedAt !== undefined, 10000, 'both disconnected');
  t.diagnostic(`room deletion -> both disconnected in ${Math.max(customer.disconnectedAt!, listener.disconnectedAt!) - tDel} ms`);
  await waitFor(() => sink.forRoom(room).some((e) => e.event === 'room_finished'), 10000, 'room_finished webhook');

  // a still-valid token cannot re-open the terminated session
  await assert.rejects(mk('rejoin').connect(cfg.wsUrl, await issueAudioToken(cfg, { sessionId, participantIdentity: custId })));
});

test('positive control: data from a canPublishData=true participant IS delivered (validates the negative test)', async () => {
  const sessionId = randomUUID();
  const room = roomNameForSession(sessionId);
  await createSessionRoom(cfg, sessionId);
  const at = new AccessToken(cfg.apiKey, cfg.apiSecret, { identity: 'ctl_' + randomUUID(), ttl: 60 });
  at.addGrant({ room, roomJoin: true, canPublish: true, canPublishData: true, canSubscribe: true });
  const sender = mk('control-sender');
  const receiver = mk('control-receiver');
  await sender.connect(cfg.wsUrl, await at.toJwt());
  await receiver.connect(cfg.wsUrl, await issueAudioToken(cfg, { sessionId, participantIdentity: 'r_' + randomUUID() }));
  await waitFor(() => sender.remoteIdentities().length === 1, 5000, 'peer visible');
  for (let i = 0; i < 5; i++) { await sender.tryPublishData(); await new Promise((r) => setTimeout(r, 200)); }
  await waitFor(() => receiver.dataReceived > 0, 5000, 'control data received');
  await terminateSessionRoom(cfg, sessionId);
});
