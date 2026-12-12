/**
 * LiveKit Egress → S3-compatible storage feasibility (PRD §14.2–14.3, §14.6).
 * Requires local LiveKit + Egress (poc/livekit/*.yaml) and an S3 endpoint
 * (moto standing in for R2). Synthetic tones only. Uses ffprobe to inspect output.
 */
import { after, before, test } from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { mkdtempSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { GetObjectCommand } from '@aws-sdk/client-s3';
import {
  AudioCodec,
  DirectFileOutput,
  EgressClient,
  EgressStatus,
  EncodedFileOutput,
  EncodedFileType,
  EncodingOptions,
  S3Upload,
} from 'livekit-server-sdk';
import { dispose } from '@livekit/rtc-node';
import { configFromEnv, createSessionRoom, issueAudioToken, roomNameForSession, terminateSessionRoom } from '../src/livekit.ts';
import { SyntheticParticipant, waitFor } from '../src/participant.ts';
import { ensureBucket, recordingObjectKey, s3FromEnv, sha256OfObject } from '../src/storage.ts';
import { WebhookSink } from '../src/webhook.ts';

const cfg = configFromEnv();
const egress = new EgressClient(cfg.httpUrl, cfg.apiKey, cfg.apiSecret);
const s3 = s3FromEnv();
const BUCKET = 'someone-call-recordings-dev';
const sink = new WebhookSink(cfg.apiKey, cfg.apiSecret);
const people: SyntheticParticipant[] = [];
const RECORD_SECONDS = Number(process.env.POC_RECORD_SECONDS ?? 30);
const report: Record<string, unknown>[] = [];

const s3Upload = () =>
  new S3Upload({
    accessKey: process.env.R2_ACCESS_KEY_ID ?? 'poc-local',
    secret: process.env.R2_SECRET_ACCESS_KEY ?? 'poc-local',
    region: 'auto',
    endpoint: process.env.R2_ENDPOINT ?? 'http://127.0.0.1:9000',
    bucket: BUCKET,
    forcePathStyle: true,
  });

before(async () => {
  await ensureBucket(s3, BUCKET);
  await sink.start();
});
after(async () => {
  for (const p of people) await p.disconnect();
  await sink.stop();
  await dispose();
  const out = join(process.cwd(), '..', 'results', 'egress-report.json');
  try { writeFileSync(out, JSON.stringify(report, null, 2)); } catch { /* results dir optional */ }
});

async function twoPartyRoom() {
  const sessionId = randomUUID();
  await createSessionRoom(cfg, sessionId);
  const c = new SyntheticParticipant('customer', 440), l = new SyntheticParticipant('listener', 660);
  people.push(c, l);
  await c.connect(cfg.wsUrl, await issueAudioToken(cfg, { sessionId, participantIdentity: 'c_' + randomUUID() }));
  await l.connect(cfg.wsUrl, await issueAudioToken(cfg, { sessionId, participantIdentity: 'l_' + randomUUID() }));
  await c.publishTone();
  await l.publishTone();
  await waitFor(() => c.subscribedRemoteAudioCount() === 1 && l.subscribedRemoteAudioCount() === 1, 10000, 'audio flowing');
  return { sessionId, room: roomNameForSession(sessionId), c, l };
}

async function waitStatus(egressId: string, want: EgressStatus[], timeoutMs: number) {
  const start = Date.now();
  for (;;) {
    const [info] = await egress.listEgress({ egressId });
    if (info && want.includes(info.status)) return info;
    if (info && [EgressStatus.EGRESS_FAILED, EgressStatus.EGRESS_ABORTED, EgressStatus.EGRESS_LIMIT_REACHED].includes(info.status) && !want.includes(info.status))
      throw new Error(`egress ${egressId} ${EgressStatus[info.status]}: ${info.error}`);
    if (Date.now() - start > timeoutMs) throw new Error(`egress ${egressId} stuck in ${info ? EgressStatus[info.status] : 'unknown'}`);
    await new Promise((r) => setTimeout(r, 200));
  }
}

function probe(bytes: Uint8Array) {
  const dir = mkdtempSync(join(tmpdir(), 'egress-'));
  const f = join(dir, 'rec.ogg');
  writeFileSync(f, bytes);
  const j = JSON.parse(execFileSync('ffprobe', ['-v', 'error', '-show_format', '-show_streams', '-of', 'json', f]).toString());
  const a = j.streams.find((s: any) => s.codec_type === 'audio');
  return { codec: a?.codec_name, channels: a?.channels, sampleRate: Number(a?.sample_rate), container: j.format.format_name, durationS: Number(j.format.duration) };
}

async function download(key: string) {
  const o = await s3.send(new GetObjectCommand({ Bucket: BUCKET, Key: key }));
  return new Uint8Array(await o.Body!.transformToByteArray());
}

async function runComposite(t: any, label: string, encodingOptions?: EncodingOptions) {
  const { sessionId, room } = await twoPartyRoom();
  const recordingId = randomUUID();
  const key = recordingObjectKey(sessionId, recordingId, new Date());
  const output = new EncodedFileOutput({ fileType: EncodedFileType.OGG, filepath: key, output: { case: 's3', value: s3Upload() } });

  const tReq = Date.now();
  const info = await egress.startRoomCompositeEgress(room, output, { audioOnly: true, encodingOptions });
  const active = await waitStatus(info.egressId, [EgressStatus.EGRESS_ACTIVE], 30000);
  const startupMs = Date.now() - tReq;
  await new Promise((r) => setTimeout(r, RECORD_SECONDS * 1000));
  await egress.stopEgress(info.egressId);
  const ended = await waitStatus(info.egressId, [EgressStatus.EGRESS_COMPLETE], 60000);
  const finaliseMs = Date.now() - tReq - startupMs - RECORD_SECONDS * 1000;
  await terminateSessionRoom(cfg, sessionId);

  const file = ended.fileResults[0];
  assert.ok(file, 'egress reported a file result');
  assert.equal(file.filename, key, 'egress wrote exactly the PII-free key requested');
  const bytes = await download(key);
  const { sha256, size } = await sha256OfObject(s3, BUCKET, key);
  const p = probe(bytes);
  const kbps = (size * 8) / 1000 / p.durationS;
  const r = {
    label, egressId: info.egressId, startupMs, finaliseMs, recordSeconds: RECORD_SECONDS,
    reportedSize: Number(file.size), storedSize: size, sha256, ...p,
    avgKbps: Number(kbps.toFixed(1)),
    projectedMBPerHour: Number(((kbps * 3600) / 8 / 1000).toFixed(1)),
    egressStartedWebhook: sink.events.some((e) => e.event === 'egress_started'),
    egressEndedWebhook: sink.events.some((e) => e.event === 'egress_ended'),
    activeStatusAt: Number(active.startedAt),
  };
  report.push(r);
  t.diagnostic(JSON.stringify(r));
  assert.equal(p.codec, 'opus');
  assert.match(p.container, /ogg/);
  assert.ok(Math.abs(p.durationS - RECORD_SECONDS) < 4, `duration ≈ ${RECORD_SECONDS}s (got ${p.durationS})`);
  assert.equal(size, Number(file.size), 'stored object size matches egress report');
  return r;
}

test('RoomComposite audio-only → OGG/Opus → S3 (default encoding)', async (t) => {
  await runComposite(t, 'composite-default');
});

test('RoomComposite audio-only → OGG/Opus → S3 (requested 32 kbps)', async (t) => {
  await runComposite(t, 'composite-32kbps', new EncodingOptions({ audioCodec: AudioCodec.OPUS, audioBitrate: 32, audioFrequency: 48000 }));
});

test('Track egress per participant → OGG (evidence attribution option)', async (t) => {
  const { sessionId, room, c, l } = await twoPartyRoom();
  const tracks = [c, l].map((p) => [...p.room.localParticipant!.trackPublications.values()][0].sid!);
  const recs = await Promise.all(tracks.map(async (trackSid) => {
    const key = recordingObjectKey(sessionId, randomUUID(), new Date());
    const out = new DirectFileOutput({ filepath: key, output: { case: 's3', value: s3Upload() } });
    const info = await egress.startTrackEgress(room, out, trackSid);
    return { key, info };
  }));
  for (const r of recs) await waitStatus(r.info.egressId, [EgressStatus.EGRESS_ACTIVE], 30000);
  await new Promise((r) => setTimeout(r, RECORD_SECONDS * 1000));
  for (const r of recs) await egress.stopEgress(r.info.egressId);
  for (const r of recs) {
    const ended = await waitStatus(r.info.egressId, [EgressStatus.EGRESS_COMPLETE], 60000);
    const bytes = await download(r.key);
    const p = probe(bytes);
    const kbps = (bytes.length * 8) / 1000 / p.durationS;
    const res = { label: 'track', egressId: r.info.egressId, storedSize: bytes.length, ...p, avgKbps: Number(kbps.toFixed(1)),
      projectedMBPerHour: Number(((kbps * 3600) / 8 / 1000).toFixed(1)), filename: ended.fileResults[0]?.filename };
    report.push(res);
    t.diagnostic(JSON.stringify(res));
    assert.equal(p.codec, 'opus');
  }
  await terminateSessionRoom(cfg, sessionId);
});

test('room deletion (deadline termination) finalises an in-progress recording', async (t) => {
  const { sessionId, room } = await twoPartyRoom();
  const key = recordingObjectKey(sessionId, randomUUID(), new Date());
  const output = new EncodedFileOutput({ fileType: EncodedFileType.OGG, filepath: key, output: { case: 's3', value: s3Upload() } });
  const info = await egress.startRoomCompositeEgress(room, output, { audioOnly: true });
  await waitStatus(info.egressId, [EgressStatus.EGRESS_ACTIVE], 30000);
  await new Promise((r) => setTimeout(r, 8000));
  await terminateSessionRoom(cfg, sessionId); // no explicit stopEgress
  const ended = await waitStatus(info.egressId, [EgressStatus.EGRESS_COMPLETE, EgressStatus.EGRESS_ABORTED, EgressStatus.EGRESS_FAILED], 60000);
  const bytes = await download(key).catch(() => undefined);
  t.diagnostic(`after DeleteRoom: status=${EgressStatus[ended.status]} uploaded=${!!bytes} size=${bytes?.length ?? 0} error=${ended.error || '-'}`);
  assert.equal(ended.status, EgressStatus.EGRESS_COMPLETE, 'recording completes when room is deleted');
  assert.ok(bytes && bytes.length > 0, 'file uploaded');
});
