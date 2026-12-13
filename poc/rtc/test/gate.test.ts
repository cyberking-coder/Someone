/**
 * D-009 recording-readiness media gate and D-016 recording-interruption handling.
 * Local LiveKit 1.14.0 + Egress 1.15.0 + moto. Synthetic tones only.
 *
 *  Finding: RoomComposite audio-only Egress never reaches EGRESS_ACTIVE with zero published
 *  tracks (probe 0). So the gate is on SUBSCRIPTION, enforced by the SFU:
 *  A. Participants join WAITING (may publish mic, may NOT subscribe). Neither decodes any peer
 *     audio, even if the client forces a subscription. Egress -> EGRESS_ACTIVE -> server grants
 *     canSubscribe -> audio flows. The recording covers everything either human could hear.
 *  B. Recording stops mid-call -> egress_ended webhook -> server revokes canSubscribe -> peers
 *     stop decoding audio -> one controlled recovery (new Egress ACTIVE, re-grant).
 */
import { after, before, test } from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { mkdtempSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { GetObjectCommand } from '@aws-sdk/client-s3';
import { AudioCodec, EgressClient, EgressStatus, EncodedFileOutput, EncodedFileType, EncodingOptions, S3Upload } from 'livekit-server-sdk';
import { dispose } from '@livekit/rtc-node';
import {
  configFromEnv, createSessionRoom, grantListening, issueAudioToken, issueWaitingToken, revokeListening, roomNameForSession, terminateSessionRoom,
} from '../src/livekit.ts';
import { SyntheticParticipant, waitFor } from '../src/participant.ts';
import { ensureBucket, recordingObjectKey, s3FromEnv } from '../src/storage.ts';
import { WebhookSink } from '../src/webhook.ts';

const cfg = configFromEnv();
const egress = new EgressClient(cfg.httpUrl, cfg.apiKey, cfg.apiSecret);
const s3 = s3FromEnv();
const BUCKET = 'someone-call-recordings-dev';
const sink = new WebhookSink(cfg.apiKey, cfg.apiSecret);
const people: SyntheticParticipant[] = [];
const results: Record<string, unknown> = {};

before(async () => { await ensureBucket(s3, BUCKET); await sink.start(); });
after(async () => {
  for (const p of people) await p.disconnect();
  await sink.stop();
  await dispose();
  try { writeFileSync(join(process.cwd(), '..', 'results', 'gate-report.json'), JSON.stringify(results, null, 2)); } catch { /* optional */ }
});

const s3Upload = () => new S3Upload({ accessKey: 'poc-local', secret: 'poc-local', region: 'auto', endpoint: 'http://127.0.0.1:9000', bucket: BUCKET, forcePathStyle: true });
const enc32 = () => new EncodingOptions({ audioCodec: AudioCodec.OPUS, audioBitrate: 32, audioFrequency: 48000 });

async function waitStatus(id: string, want: EgressStatus[], ms: number) {
  const t0 = Date.now();
  for (;;) {
    const [i] = await egress.listEgress({ egressId: id });
    if (i && want.includes(i.status)) return i;
    if (Date.now() - t0 > ms) return i; // caller asserts
    await new Promise((r) => setTimeout(r, 100));
  }
}

/** Mean volume (dB) of a time window, via ffmpeg volumedetect (stats go to stderr). */
function meanVolume(bytes: Uint8Array, fromS: number, durS: number): number {
  const dir = mkdtempSync(join(tmpdir(), 'gate-'));
  const f = join(dir, 'r.ogg');
  writeFileSync(f, bytes);
  const r = spawnSync('ffmpeg', ['-hide_banner', '-ss', String(fromS), '-t', String(durS), '-i', f, '-af', 'volumedetect', '-f', 'null', '-']);
  const m = /mean_volume: (-?[\d.]+) dB/.exec(r.stderr.toString());
  return m ? Number(m[1]) : NaN;
}

const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));
async function startRec(room: string, sessionId: string) {
  const key = recordingObjectKey(sessionId, randomUUID(), new Date());
  const t0 = Date.now();
  const info = await egress.startRoomCompositeEgress(room,
    new EncodedFileOutput({ fileType: EncodedFileType.OGG, filepath: key, output: { case: 's3', value: s3Upload() } }),
    { audioOnly: true, encodingOptions: enc32() });
  const a = await waitStatus(info.egressId, [EgressStatus.EGRESS_ACTIVE], 15000);
  return { id: info.egressId, key, status: a?.status, activeMs: Date.now() - t0 };
}

async function gatedRoom() {
  const sessionId = randomUUID();
  await createSessionRoom(cfg, sessionId);
  const ids = ['c_' + randomUUID(), 'l_' + randomUUID()];
  const c = new SyntheticParticipant('customer', 440), l = new SyntheticParticipant('listener', 660);
  people.push(c, l);
  await c.connect(cfg.wsUrl, await issueWaitingToken(cfg, { sessionId, participantIdentity: ids[0] }));
  await l.connect(cfg.wsUrl, await issueWaitingToken(cfg, { sessionId, participantIdentity: ids[1] }));
  return { sessionId, room: roomNameForSession(sessionId), c, l, ids };
}

const timeout = (ms: number, msg: string) => new Promise((_, rej) => setTimeout(() => rej(new Error(msg)), ms));

test('0. probe: Egress with zero published tracks does not become ACTIVE (why the gate is on subscription)', async (t) => {
  const sessionId = randomUUID();
  await createSessionRoom(cfg, sessionId);
  const c = new SyntheticParticipant('probe', 440); people.push(c);
  await c.connect(cfg.wsUrl, await issueAudioToken(cfg, { sessionId, participantIdentity: 'p_' + randomUUID() }));
  const r = await startRec(roomNameForSession(sessionId), sessionId);
  results.probeZeroTrackEgressStatusAfter15s = EgressStatus[r.status ?? 0];
  t.diagnostic(`zero tracks -> ${EgressStatus[r.status ?? 0]} after ${r.activeMs} ms`);
  assert.notEqual(r.status, EgressStatus.EGRESS_ACTIVE, 'documented finding still holds');
  await egress.stopEgress(r.id).catch(() => {});
  await terminateSessionRoom(cfg, sessionId);
  await c.disconnect();
});

test('A. subscription gate: no peer audio before EGRESS_ACTIVE; audio only after server grant', async (t) => {
  const { sessionId, room, c, l, ids } = await gatedRoom();

  // 1. WAITING: both publish their microphone (allowed) but cannot subscribe.
  await c.publishTone(); await l.publishTone();
  await waitFor(() => c.remotePublishedAt.length >= 1 && l.remotePublishedAt.length >= 1, 10000, 'peers see each other\'s publication');
  const forced = c.forceSubscribeAll() + l.forceSubscribeAll(); // a modified client tries to listen anyway
  await sleep(3000);
  results.waiting = { forcedSubscribeAttempts: forced, loudFramesC: c.loudFramesReceived, loudFramesL: l.loudFramesReceived, subscribedC: c.subscribedRemoteAudioCount(), subscribedL: l.subscribedRemoteAudioCount() };
  t.diagnostic(`waiting: forced=${forced}, frames heard c=${c.loudFramesReceived} l=${l.loudFramesReceived}`);
  assert.equal(c.loudFramesReceived + l.loudFramesReceived, 0, 'no peer audio decoded while WAITING, even with client-forced subscription');

  // 2. Recording starts; still no peer audio until the server grants listening.
  const rec = await startRec(room, sessionId);
  results.egressActiveMs = rec.activeMs;
  t.diagnostic(`egress ACTIVE in ${rec.activeMs} ms`);
  assert.equal(rec.status, EgressStatus.EGRESS_ACTIVE, 'egress ACTIVE within 15 s');
  await sleep(2000);
  assert.equal(c.loudFramesReceived + l.loudFramesReceived, 0, 'still no peer audio before the grant');

  // 3. Server grant after EGRESS_ACTIVE.
  const tGrant = Date.now();
  await grantListening(cfg, sessionId, ids[0]);
  await grantListening(cfg, sessionId, ids[1]);
  let clientResubscribed = false;
  try {
    await waitFor(() => c.loudFramesReceived > 0 && l.loudFramesReceived > 0, 5000, 'auto-subscribe after grant');
  } catch {
    // The client app re-requests subscriptions on ParticipantPermissionsChanged.
    clientResubscribed = true;
    c.forceSubscribeAll(); l.forceSubscribeAll();
    await waitFor(() => c.loudFramesReceived > 0 && l.loudFramesReceived > 0, 10000, 'audio after grant + resubscribe');
  }
  const grantToAudioMs = Math.max(c.firstLoudFrameAt!, l.firstLoudFrameAt!) - tGrant;
  results.grant = { grantToMutualAudioMs: grantToAudioMs, neededClientResubscribe: clientResubscribed };
  t.diagnostic(`grant -> both peers hear audio in ${grantToAudioMs} ms (client resubscribe needed: ${clientResubscribed})`);
  assert.ok(c.firstLoudFrameAt! >= tGrant && l.firstLoudFrameAt! >= tGrant, 'first audio heard only after grant');
  await sleep(6000);

  await egress.stopEgress(rec.id);
  const done = await waitStatus(rec.id, [EgressStatus.EGRESS_COMPLETE], 60000);
  assert.equal(done?.status, EgressStatus.EGRESS_COMPLETE);
  await terminateSessionRoom(cfg, sessionId);

  // 4. The recording covers everything either human could hear (and the waiting period).
  const o = await s3.send(new GetObjectCommand({ Bucket: BUCKET, Key: rec.key }));
  const bytes = new Uint8Array(await o.Body!.transformToByteArray());
  const grantOffsetS = (tGrant - Number(done!.startedAt / 1_000_000n)) / 1000;
  const beforeGrant = meanVolume(bytes, 0.3, Math.max(0.5, grantOffsetS - 0.3));
  const afterGrant = meanVolume(bytes, grantOffsetS + 1, 4);
  results.recording = { grantOffsetS: Number(grantOffsetS.toFixed(2)), meanDbBeforeGrant: beforeGrant, meanDbAfterGrant: afterGrant, sizeBytes: bytes.length };
  t.diagnostic(`recording mean ${beforeGrant} dB before grant, ${afterGrant} dB after (grant at ${grantOffsetS.toFixed(1)} s)`);
  assert.ok(afterGrant >= -40, 'conversation after grant is recorded');
  assert.ok(beforeGrant >= -40, 'recording already had audio before anyone could hear the peer');
});

test('B. recording interruption: egress ends -> listening revoked -> one controlled recovery', async (t) => {
  const { sessionId, room, c, l, ids } = await gatedRoom();
  await c.publishTone(); await l.publishTone();
  const first = await startRec(room, sessionId);
  assert.equal(first.status, EgressStatus.EGRESS_ACTIVE);
  for (const id of ids) await grantListening(cfg, sessionId, id);
  await waitFor(() => c.loudFramesReceived > 0 && l.loudFramesReceived > 0, 10000, 'audio').catch(async () => {
    c.forceSubscribeAll(); l.forceSubscribeAll();
    await waitFor(() => c.loudFramesReceived > 0 && l.loudFramesReceived > 0, 10000, 'audio after resubscribe');
  });
  await sleep(2000);

  // Backend reaction: egress_ended for a live session's room -> revoke listening.
  let revokedAt = 0;
  const handled = new Promise<void>((resolve) => {
    sink.onEvent(async (e) => {
      if (e.event === 'egress_ended' && e.room === room && !revokedAt) {
        for (const id of ids) await revokeListening(cfg, sessionId, id);
        revokedAt = Date.now();
        resolve();
      }
    });
  });
  const tFail = Date.now();
  await egress.stopEgress(first.id); // simulated recording failure
  await Promise.race([handled, timeout(15000, 'egress_ended webhook not received')]);
  await sleep(1500);
  const frozen = [c.loudFramesReceived, l.loudFramesReceived];
  c.forceSubscribeAll(); l.forceSubscribeAll(); // modified client tries to keep listening
  await sleep(3000);
  const lastHeard = Math.max(c.lastLoudFrameAt!, l.lastLoudFrameAt!);
  results.interruption = {
    failureToRevokeMs: revokedAt - tFail,
    failureToLastPeerAudioMs: lastHeard - tFail,
    framesAfterRevokeAndForcedSubscribe: c.loudFramesReceived + l.loudFramesReceived - frozen[0] - frozen[1],
  };
  t.diagnostic(`recording stop -> revoke ${revokedAt - tFail} ms; last peer audio ${lastHeard - tFail} ms after failure`);
  assert.equal(c.loudFramesReceived + l.loudFramesReceived, frozen[0] + frozen[1], 'no peer audio while recording is down');
  assert.ok(lastHeard - tFail < 10000, 'unrecorded audio stops within 10 s of recording failure');

  // One controlled recovery: new Egress ACTIVE (publishers still publishing), then re-grant.
  const tRec = Date.now();
  const second = await startRec(room, sessionId);
  assert.equal(second.status, EgressStatus.EGRESS_ACTIVE, 'recovery egress ACTIVE');
  for (const id of ids) await grantListening(cfg, sessionId, id);
  const n0 = [c.loudFramesReceived, l.loudFramesReceived];
  await waitFor(() => c.loudFramesReceived > n0[0] && l.loudFramesReceived > n0[1], 5000, 'resume').catch(async () => {
    c.forceSubscribeAll(); l.forceSubscribeAll();
    await waitFor(() => c.loudFramesReceived > n0[0] && l.loudFramesReceived > n0[1], 10000, 'resume after resubscribe');
  });
  (results.interruption as any).recoveryMs = Date.now() - tRec;
  (results.interruption as any).recoveryEgressActiveMs = second.activeMs;
  t.diagnostic(`recovery (egress ACTIVE ${second.activeMs} ms + re-grant) audio resumed in ${Date.now() - tRec} ms`);
  await egress.stopEgress(second.id);
  await terminateSessionRoom(cfg, sessionId);
});
