/**
 * Storage feasibility tests. Requires an S3-compatible endpoint
 * (default: moto at http://127.0.0.1:9000). Synthetic bytes only.
 */
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createHash, randomBytes, randomUUID } from 'node:crypto';
import {
  deleteAndVerify,
  ensureBucket,
  evidenceObjectKey,
  objectExists,
  playbackUrl,
  preserveToEvidence,
  putObject,
  recordingObjectKey,
  s3FromEnv,
  sha256OfObject,
} from '../src/storage.ts';

const s3 = s3FromEnv();
const REC = 'someone-call-recordings-dev';
const EVD = 'someone-safety-evidence-dev';

test('object keys follow PRD shape and reject non-UUID (PII) input', () => {
  const s = randomUUID(), r = randomUUID();
  const key = recordingObjectKey(s, r, new Date(Date.UTC(2026, 0, 5, 23, 59)));
  assert.equal(key, `recordings/2026/01/05/${s}/${r}.ogg`);
  assert.throws(() => recordingObjectKey('priya@example.com', r, new Date()));
  assert.equal(evidenceObjectKey(s, r), `evidence/${s}/${r}.ogg`);
});

test('upload → trusted SHA-256 → evidence copy verified → temp delete verified', async () => {
  await ensureBucket(s3, REC);
  await ensureBucket(s3, EVD);
  const bytes = randomBytes(256 * 1024); // synthetic "recording"
  const expected = createHash('sha256').update(bytes).digest('hex');
  const s = randomUUID(), r = randomUUID(), c = randomUUID();
  const key = recordingObjectKey(s, r, new Date());
  await putObject(s3, REC, key, bytes);

  const { sha256, size, etag } = await sha256OfObject(s3, REC, key);
  assert.equal(sha256, expected);
  assert.equal(size, bytes.length);
  assert.notEqual(etag?.replaceAll('"', ''), sha256, 'ETag must not be treated as SHA-256');

  const ev = evidenceObjectKey(c, r);
  const res = await preserveToEvidence(s3, { bucket: REC, key, sha256 }, { bucket: EVD, key: ev });
  assert.ok(res.ok, 'evidence copy hash matches');

  assert.ok(await deleteAndVerify(s3, REC, key), 'temporary copy deleted and HEAD confirms 404');
  assert.ok(await objectExists(s3, EVD, ev), 'evidence copy survives');
});

test('presigned playback URL: valid within TTL, TTL signed and capped at 60s (expiry rejection proven only on real R2)', async (t) => {
  await ensureBucket(s3, EVD);
  const key = evidenceObjectKey(randomUUID(), randomUUID());
  await putObject(s3, EVD, key, randomBytes(1024));

  await assert.rejects(playbackUrl(s3, EVD, key, 3600), /exceeds policy/);

  const url = await playbackUrl(s3, EVD, key, 2);
  const q = new URL(url).searchParams;
  assert.equal(q.get('X-Amz-Expires'), '2', 'TTL is embedded in the SigV4 signature');
  assert.ok(q.get('X-Amz-Signature'), 'URL is signed');
  const ok = await fetch(url);
  assert.equal(ok.status, 200);
  await ok.arrayBuffer();

  await new Promise((r) => setTimeout(r, 3500));
  const expired = await fetch(url);
  await expired.arrayBuffer();
  if (!process.env.R2_ENDPOINT && expired.status === 200) {
    // moto (default mode) does not validate presign expiry; with auth mode it 500s on presigned URLs.
    t.diagnostic('EMULATOR LIMITATION: expiry enforcement of signed URLs must be verified on real R2');
    return;
  }
  assert.equal(expired.status, 403, `expired signed URL must be refused (got ${expired.status})`);
});

test('anonymous (unsigned) GET on private bucket is refused', async (t) => {
  await ensureBucket(s3, REC);
  const key = recordingObjectKey(randomUUID(), randomUUID(), new Date());
  await putObject(s3, REC, key, randomBytes(64));
  const endpoint = process.env.R2_ENDPOINT ?? 'http://127.0.0.1:9000';
  const res = await fetch(`${endpoint}/${REC}/${key}`);
  await res.arrayBuffer();
  if (res.status === 200 && !process.env.R2_ENDPOINT) {
    // moto does not enforce authentication by default; this must be proven on real R2.
    t.diagnostic('EMULATOR LIMITATION: moto served an unsigned GET; private-bucket enforcement must be verified on real R2');
    t.skip('not provable on moto');
    return;
  }
  assert.ok([401, 403].includes(res.status), `expected 401/403, got ${res.status}`);
});
