/**
 * Phase 0 POC — S3-compatible recording storage operations (Cloudflare R2 target).
 *
 * Locally exercised against `moto` (S3 emulator). R2-specific behaviour that an
 * emulator cannot prove is listed in docs/VENDOR_COSTS.md / IMPLEMENTATION_PLAN.md
 * as items to re-verify against a real R2 dev bucket once credentials exist.
 */
import { createHash, randomUUID } from 'node:crypto';
import {
  CopyObjectCommand,
  CreateBucketCommand,
  DeleteObjectCommand,
  GetObjectCommand,
  HeadObjectCommand,
  PutObjectCommand,
  S3Client,
} from '@aws-sdk/client-s3';
import { getSignedUrl } from '@aws-sdk/s3-request-presigner';

export const MAX_PLAYBACK_URL_TTL_SECONDS = 60; // PRD §14.11

export function s3FromEnv(): S3Client {
  return new S3Client({
    region: 'auto', // R2 uses "auto"
    endpoint: process.env.R2_ENDPOINT ?? 'http://127.0.0.1:9000',
    forcePathStyle: true,
    credentials: {
      accessKeyId: process.env.R2_ACCESS_KEY_ID ?? 'poc-local',
      secretAccessKey: process.env.R2_SECRET_ACCESS_KEY ?? 'poc-local',
    },
  });
}

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** recordings/{yyyy}/{mm}/{dd}/{session_uuid}/{recording_uuid}.ogg — UTC date, no PII. */
export function recordingObjectKey(sessionId: string, recordingId: string, at: Date): string {
  if (!UUID.test(sessionId) || !UUID.test(recordingId)) throw new Error('ids must be UUIDs');
  const y = at.getUTCFullYear();
  const m = String(at.getUTCMonth() + 1).padStart(2, '0');
  const d = String(at.getUTCDate()).padStart(2, '0');
  return `recordings/${y}/${m}/${d}/${sessionId}/${recordingId}.ogg`;
}

export function evidenceObjectKey(caseId: string, recordingId: string): string {
  if (!UUID.test(caseId) || !UUID.test(recordingId)) throw new Error('ids must be UUIDs');
  return `evidence/${caseId}/${recordingId}.ogg`;
}

export async function ensureBucket(s3: S3Client, bucket: string) {
  try {
    await s3.send(new CreateBucketCommand({ Bucket: bucket }));
  } catch (e: any) {
    if (!['BucketAlreadyOwnedByYou', 'BucketAlreadyExists'].includes(e?.name)) throw e;
  }
}

export async function putObject(s3: S3Client, bucket: string, key: string, body: Uint8Array) {
  await s3.send(new PutObjectCommand({ Bucket: bucket, Key: key, Body: body, ContentType: 'audio/ogg' }));
}

/**
 * Trusted server-side SHA-256: stream the stored bytes and hash them.
 * We never treat the S3 ETag as a SHA-256 (it is MD5 or a multipart composite).
 */
export async function sha256OfObject(s3: S3Client, bucket: string, key: string): Promise<{ sha256: string; size: number; etag?: string }> {
  const out = await s3.send(new GetObjectCommand({ Bucket: bucket, Key: key }));
  const h = createHash('sha256');
  let size = 0;
  for await (const chunk of out.Body as AsyncIterable<Uint8Array>) {
    h.update(chunk);
    size += chunk.byteLength;
  }
  return { sha256: h.digest('hex'), size, etag: out.ETag };
}

export async function objectExists(s3: S3Client, bucket: string, key: string): Promise<boolean> {
  try {
    await s3.send(new HeadObjectCommand({ Bucket: bucket, Key: key }));
    return true;
  } catch (e: any) {
    if (e?.$metadata?.httpStatusCode === 404 || e?.name === 'NotFound') return false;
    throw e;
  }
}

/** Delete then verify with HEAD (PRD §14.9 steps 4–5). */
export async function deleteAndVerify(s3: S3Client, bucket: string, key: string): Promise<boolean> {
  await s3.send(new DeleteObjectCommand({ Bucket: bucket, Key: key }));
  return !(await objectExists(s3, bucket, key));
}

/** Copy to evidence bucket and verify the copy's hash matches the source hash. */
export async function preserveToEvidence(
  s3: S3Client,
  src: { bucket: string; key: string; sha256: string },
  dst: { bucket: string; key: string },
): Promise<{ ok: boolean; copiedSha256: string }> {
  await s3.send(
    new CopyObjectCommand({ Bucket: dst.bucket, Key: dst.key, CopySource: `${src.bucket}/${src.key}` }),
  );
  const { sha256 } = await sha256OfObject(s3, dst.bucket, dst.key);
  return { ok: sha256 === src.sha256, copiedSha256: sha256 };
}

export async function playbackUrl(s3: S3Client, bucket: string, key: string, ttlSeconds: number): Promise<string> {
  if (ttlSeconds > MAX_PLAYBACK_URL_TTL_SECONDS) throw new Error('playback URL TTL exceeds policy');
  return getSignedUrl(s3, new GetObjectCommand({ Bucket: bucket, Key: key }), { expiresIn: ttlSeconds });
}

export { randomUUID };
