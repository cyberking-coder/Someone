import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { MAX_RUN_MS, runCleanup, type Env } from '../src/index';
import {
  MAX_SKEW_SECONDS, NONCE_RETENTION_SECONDS, canonicalPath, canonicalQuery, signRequest, stringToSign, verifyRequest,
  type Keyring,
} from '../src/signing';

const SECRET = 'test-secret-'.padEnd(48, 'x');
const SECRET2 = 'rotated-secret-'.padEnd(48, 'z');
const KEY_ID = 'test-2026-12';
const uuid = () => crypto.randomUUID();
const key = () => `recordings/2026/12/13/${uuid()}/${uuid()}.ogg`;
const enc = new TextEncoder();

/** In-memory R2 binding double. */
class FakeR2 {
  objects = new Map<string, Uint8Array>();
  failDelete = new Set<string>();
  ignoreDelete = new Set<string>(); // delete "succeeds" but object remains
  deletes: string[] = [];
  async delete(k: string) {
    this.deletes.push(k);
    if (this.failDelete.has(k)) throw Object.assign(new Error('boom'), { name: 'R2InternalError' });
    if (!this.ignoreDelete.has(k)) this.objects.delete(k);
  }
  async head(k: string) {
    return this.objects.has(k) ? ({ key: k } as unknown as R2Object) : null;
  }
}

type Rec = { key: string; status: string; fence?: number; leaseExpired?: boolean; held?: boolean };

/** Fake backend mirroring poc/sql/002_recording_lifecycle.sql v2 semantics + v2 signature checks. */
class FakeBackend {
  recs = new Map<string, Rec>();
  nonces = new Set<string>();
  fenceSeq = 0;
  rejected: string[] = [];
  calls: string[] = [];
  hooks: { beforeConfirm?: (id: string, r: Rec) => void } = {};

  async handle(req: Request): Promise<Response> {
    const body = new Uint8Array(await req.arrayBuffer());
    const v = await verifyRequest({
      environment: 'test', keyring: { [KEY_ID]: SECRET }, method: req.method, url: req.url, body, headers: req.headers,
      consumeNonce: async (k, n) => (this.nonces.has(k + n) ? false : (this.nonces.add(k + n), true)),
    });
    if (!v.ok) { this.rejected.push(v.reason); return new Response(JSON.stringify({ success: false, error: { code: v.reason } }), { status: 401 }); }
    const path = new URL(req.url).pathname.split('/').pop()!;
    this.calls.push(path);
    const p = JSON.parse(new TextDecoder().decode(body));
    const ok = (data: unknown) => new Response(JSON.stringify({ success: true, data, requestId: uuid() }));
    if (path === 'claim-cleanup-jobs') {
      const jobs = [];
      for (const [id, r] of this.recs) {
        if (jobs.length >= p.limit) break;
        let phase: string | undefined;
        if (['VERIFIED', 'UPLOADED'].includes(r.status) && !r.held) { r.status = 'DELETION_CLAIMED'; phase = 'DELETE'; }
        else if (r.status === 'DELETION_CLAIMED' && r.leaseExpired) phase = 'DELETE';
        else if (r.status === 'DELETION_COMMITTED' && r.leaseExpired) phase = r.held ? 'VERIFY_ONLY' : 'RESUME';
        if (!phase) continue;
        r.fence = ++this.fenceSeq; r.leaseExpired = false;
        jobs.push({ recording_id: id, bucket: 'b', object_key: r.key, fence: String(r.fence), phase });
      }
      return ok({ jobs });
    }
    const r = this.recs.get(p.recording_id)!;
    if (path === 'confirm-cleanup-job') {
      this.hooks.beforeConfirm?.(p.recording_id, r);
      if (String(r.fence) !== p.fence) return ok({ result: 'STALE_FENCE' });
      if (r.status !== 'DELETION_CLAIMED') return ok({ result: 'INVALID_STATE' });
      if (r.held) return ok({ result: 'HELD' });
      r.status = 'DELETION_COMMITTED';
      return ok({ result: 'COMMITTED' });
    }
    if (path === 'complete-cleanup-job') {
      if (String(r.fence) !== p.fence) return ok({ result: 'STALE_FENCE' });
      if (r.status !== 'DELETION_COMMITTED') return ok({ result: 'INVALID_STATE' });
      if (!p.object_present) { r.status = 'DELETED'; return ok({ result: r.held ? 'DELETED_EVIDENCE_UNAVAILABLE' : 'DELETED' }); }
      if (r.held) { r.status = 'PRESERVATION_PENDING'; return ok({ result: 'PRESERVATION_PENDING' }); }
      r.leaseExpired = true;
      return ok({ result: 'RETRY' });
    }
    return new Response('not found', { status: 404 });
  }
  /** Safety report: hold placed under the same semantics as place_evidence_hold. */
  hold(id: string) {
    const r = this.recs.get(id)!;
    r.held = true;
    if (['VERIFIED', 'UPLOADED', 'DELETION_CLAIMED'].includes(r.status)) { r.status = 'PRESERVATION_PENDING'; r.fence = undefined; }
  }
  expireLeases() { for (const r of this.recs.values()) r.leaseExpired = true; }
}

let r2: FakeR2, backend: FakeBackend, env: Env;
beforeEach(() => {
  r2 = new FakeR2();
  backend = new FakeBackend();
  env = { RECORDINGS: r2 as unknown as R2Bucket, BACKEND_URL: 'https://backend.test/functions/v1', WORKER_KEY_ID: KEY_ID, WORKER_BACKEND_SECRET: SECRET };
  vi.stubGlobal('fetch', (input: RequestInfo, init?: RequestInit) => backend.handle(new Request(input, init)));
  vi.spyOn(console, 'log').mockImplementation(() => {});
  vi.spyOn(console, 'error').mockImplementation(() => {});
});
afterEach(() => { vi.unstubAllGlobals(); vi.restoreAllMocks(); });

function seed(n: number, status = 'VERIFIED') {
  const ids: string[] = [];
  for (let i = 0; i < n; i++) {
    const id = uuid(), k = key();
    r2.objects.set(k, new Uint8Array([1]));
    backend.recs.set(id, { key: k, status });
    ids.push(id);
  }
  return ids;
}
const rec = (id: string) => backend.recs.get(id)!;

describe('recording cleanup worker (D-005 v2 protocol)', () => {
  it('claims, commits, deletes, verifies with head() and completes', async () => {
    seed(3);
    const tally = await runCleanup(env);
    expect(tally.DELETED).toBe(3);
    expect(r2.objects.size).toBe(0);
    expect([...backend.recs.values()].every((r) => r.status === 'DELETED')).toBe(true);
    expect(backend.rejected).toEqual([]);
  });

  it('hold before commit: confirm refused, no delete, preserved', async () => {
    const [held, normal] = seed(2);
    backend.hooks.beforeConfirm = (id) => { if (id === held) backend.hold(id); };
    const tally = await runCleanup(env);
    expect(tally.SKIPPED + tally.STALE_FENCE).toBe(1);
    expect(r2.deletes).not.toContain(rec(held).key);
    expect(rec(held).status).toBe('PRESERVATION_PENDING');
    expect(rec(normal).status).toBe('DELETED');
  });

  it('stale fence: a re-claimed job cannot be confirmed or deleted by the old worker', async () => {
    const [id] = seed(1);
    backend.hooks.beforeConfirm = (_i, r) => { r.fence = ++backend.fenceSeq; }; // another worker re-claimed
    const tally = await runCleanup(env);
    expect(tally.STALE_FENCE).toBe(1);
    expect(r2.deletes).toEqual([]);
    expect(r2.objects.has(rec(id).key)).toBe(true);
  });

  it('hold after commit + delete succeeds: reported as DELETED_EVIDENCE_UNAVAILABLE (truthful)', async () => {
    const [id] = seed(1);
    const realDelete = r2.delete.bind(r2);
    r2.delete = async (k) => { backend.hold(id); return realDelete(k); };
    const tally = await runCleanup(env);
    expect(tally.DELETED_EVIDENCE_UNAVAILABLE).toBe(1);
  });

  it('hold after commit + delete throws: nothing reported; later VERIFY_ONLY run preserves without deleting', async () => {
    const [id] = seed(1);
    r2.failDelete.add(rec(id).key);
    const realDelete = r2.delete.bind(r2);
    r2.delete = async (k) => { backend.hold(id); return realDelete(k); };
    const t1 = await runCleanup(env);
    expect(t1.DEFERRED).toBe(1);
    expect(backend.calls).not.toContain('complete-cleanup-job');
    expect(rec(id).status).toBe('DELETION_COMMITTED');

    backend.expireLeases();
    r2.delete = realDelete;
    const deletesBefore = r2.deletes.length;
    const t2 = await runCleanup(env);
    expect(t2.PRESERVATION_PENDING).toBe(1);
    expect(r2.deletes.length).toBe(deletesBefore); // VERIFY_ONLY never deletes
    expect(r2.objects.has(rec(id).key)).toBe(true);
  });

  it('delete throws without a hold: deferred, then RESUME deletes after lease expiry', async () => {
    const [id] = seed(1);
    r2.failDelete.add(rec(id).key);
    expect((await runCleanup(env)).DEFERRED).toBe(1);
    r2.failDelete.clear();
    expect((await runCleanup(env)).DELETED).toBe(0); // lease not yet expired
    backend.expireLeases();
    expect((await runCleanup(env)).DELETED).toBe(1);
    expect(rec(id).status).toBe('DELETED');
  });

  it('database failure after object deletion: complete fails, later RESUME records DELETED (idempotent delete)', async () => {
    const [id] = seed(1);
    const real = backend.handle.bind(backend);
    let failComplete = true;
    backend.handle = async (req) => {
      if (failComplete && new URL(req.url).pathname.endsWith('complete-cleanup-job')) { failComplete = false; return new Response('db down', { status: 503 }); }
      return real(req);
    };
    expect((await runCleanup(env)).ERROR).toBe(1);
    expect(r2.objects.has(rec(id).key)).toBe(false);
    expect(rec(id).status).toBe('DELETION_COMMITTED');
    backend.expireLeases();
    expect((await runCleanup(env)).DELETED).toBe(1);
    expect(rec(id).status).toBe('DELETED');
  });

  it('object still present after delete: RETRY (stays committed) and is retried', async () => {
    const [id] = seed(1);
    r2.ignoreDelete.add(rec(id).key);
    expect((await runCleanup(env)).RETRY).toBe(1);
    expect(rec(id).status).toBe('DELETION_COMMITTED');
    r2.ignoreDelete.clear();
    expect((await runCleanup(env)).DELETED).toBe(1);
  });

  it('no delete starts after the run budget', async () => {
    const [id] = seed(1);
    let t = 0;
    backend.hooks.beforeConfirm = () => { t = MAX_RUN_MS + 1; }; // time passes between claim and delete
    const tally = await runCleanup(env, () => t);
    expect(tally.DEFERRED).toBe(1);
    expect(r2.deletes).toEqual([]);
    expect(rec(id).status).toBe('DELETION_COMMITTED');
  });

  it('refuses keys outside the recordings/ namespace (no confirm, no delete)', async () => {
    const id = uuid();
    r2.objects.set('evidence/x/y.ogg', new Uint8Array([1]));
    backend.recs.set(id, { key: 'evidence/x/y.ogg', status: 'VERIFIED' });
    const tally = await runCleanup(env);
    expect(tally.INVALID_KEY).toBe(1);
    expect(r2.objects.has('evidence/x/y.ogg')).toBe(true);
    expect(backend.calls).not.toContain('confirm-cleanup-job');
  });

  it('caps jobs per run to stay within Free-plan subrequest limits', async () => {
    seed(30);
    const tally = await runCleanup(env);
    expect(tally.DELETED).toBe(12);
    expect(backend.calls.length + r2.deletes.length + 12 /* heads */).toBeLessThanOrEqual(50);
  });

  it('does not log object keys', async () => {
    const ids = seed(2);
    r2.failDelete.add(rec(ids[0]).key);
    await runCleanup(env);
    const logged = JSON.stringify((console.log as any).mock.calls) + JSON.stringify((console.error as any).mock.calls);
    expect(logged).not.toMatch(/recordings\//);
  });
});

// ---------------------------------------------------------------------------------------
describe('request signing v2 (D-007)', () => {
  const URL_ = 'https://backend.test/functions/v1/claim-cleanup-jobs?b=2&a=1';
  const body = enc.encode('{"limit":12}');
  const keyring: Keyring = { [KEY_ID]: SECRET };
  const nonceStore = () => {
    const s = new Set<string>();
    return async (k: string, n: string) => (s.has(k + n) ? false : (s.add(k + n), true));
  };
  const H = (h: Record<string, string>) => new Headers(h);
  const verify = (h: Record<string, string>, over: Partial<Parameters<typeof verifyRequest>[0]> = {}) =>
    verifyRequest({ environment: 'test', keyring, method: 'POST', url: URL_, body, headers: H(h), consumeNonce: nonceStore(), ...over });
  const sign = (over: Partial<Parameters<typeof signRequest>[0]> = {}) =>
    signRequest({ keyId: KEY_ID, secret: SECRET, method: 'POST', url: URL_, body, ...over });

  it('golden string-to-sign (reference vector for the Deno port)', async () => {
    const sts = await stringToSign({
      method: 'post', url: 'https://x.test/functions/v1/confirm-cleanup-job?z=%7e&a=b+c&a=a',
      timestamp: '1797000000', nonce: '00000000-0000-4000-8000-000000000000', keyId: 'dev-2026-12', body: enc.encode(''),
    });
    expect(sts).toBe([
      'SOMEONE-HMAC-SHA256-V2', 'POST', '/functions/v1/confirm-cleanup-job', 'a=a&a=b%2Bc&z=~',
      '1797000000', '00000000-0000-4000-8000-000000000000', 'dev-2026-12',
      'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
    ].join('\n'));
  });

  it('canonicalisation: equivalent encodings agree, ambiguous paths are rejected', () => {
    expect(canonicalPath('/functions/v1/a%2db')).toBe(canonicalPath('/functions/v1/a-b'));
    expect(canonicalPath('/a/%7euser')).toBe('/a/~user');
    expect(canonicalPath('/a/b c')).toBe('/a/b%20c');
    expect(canonicalQuery('?b=2&a=1')).toBe(canonicalQuery('a=1&b=2'));
    expect(canonicalQuery('q=a+b')).toBe('q=a%2Bb'); // "+" is not a space
    for (const bad of ['/a/../b', '/a/./b', '/a//b', '/a/%2Fb', '/a/%zz']) expect(() => canonicalPath(bad)).toThrow();
  });

  it('accepts a valid request once, rejects the replay', async () => {
    const h = await sign();
    const consume = nonceStore();
    expect(await verify(h, { consumeNonce: consume })).toEqual({ ok: true, keyId: KEY_ID });
    expect(await verify(h, { consumeNonce: consume })).toEqual({ ok: false, reason: 'REPLAY' });
  });

  it('every signed component is covered: method, path, query, body, timestamp, nonce, key id', async () => {
    const h = await sign();
    const other = 'https://backend.test/functions/v1/';
    expect((await verify(h, { method: 'PUT' })).ok).toBe(false);
    expect((await verify(h, { url: other + 'confirm-cleanup-job?b=2&a=1' })).ok).toBe(false);
    expect((await verify(h, { url: other + 'claim-cleanup-jobs?b=3&a=1' })).ok).toBe(false);
    expect((await verify(h, { body: enc.encode('{"limit":13}') })).ok).toBe(false);
    expect((await verify({ ...h, 'x-someone-timestamp': String(Number(h['x-someone-timestamp']) + 1) })).ok).toBe(false);
    expect((await verify({ ...h, 'x-someone-nonce': uuid() })).ok).toBe(false);
    const ring2 = { ...keyring, 'test-2027-01': SECRET }; // same secret, different id
    expect(await verify({ ...h, 'x-someone-key-id': 'test-2027-01' }, { keyring: ring2 })).toEqual({ ok: false, reason: 'BAD_SIGNATURE' });
    // reordered query is the same canonical request
    expect((await verify(h, { url: other + 'claim-cleanup-jobs?a=1&b=2' })).ok).toBe(true);
  });

  it('clock skew window is ±300 s on the server clock', async () => {
    const now = 1_797_000_000;
    for (const [d, ok] of [[MAX_SKEW_SECONDS, true], [-MAX_SKEW_SECONDS, true], [MAX_SKEW_SECONDS + 1, false], [-MAX_SKEW_SECONDS - 1, false]] as const) {
      const h = await sign({ nowSec: now + d });
      const r = await verify(h, { nowSec: now });
      expect(r.ok).toBe(ok);
      if (!ok) expect(r).toEqual({ ok: false, reason: 'STALE' });
    }
  });

  it('key rotation: old and new keys both valid during overlap; removed key rejected', async () => {
    const ring = { [KEY_ID]: SECRET, 'test-2027-01': SECRET2 };
    const hOld = await sign();
    const hNew = await sign({ keyId: 'test-2027-01', secret: SECRET2 });
    expect((await verify(hOld, { keyring: ring })).ok).toBe(true);
    expect((await verify(hNew, { keyring: ring })).ok).toBe(true);
    const after = { 'test-2027-01': SECRET2 };
    expect(await verify(await sign(), { keyring: after })).toEqual({ ok: false, reason: 'UNKNOWN_KEY' });
  });

  it('environments are separated: a dev key is refused by a prod verifier', async () => {
    const h = await sign({ keyId: 'dev-2026-12' });
    expect(await verify(h, { environment: 'prod', keyring: { 'dev-2026-12': SECRET } })).toEqual({ ok: false, reason: 'WRONG_ENVIRONMENT' });
  });

  it('malformed headers are rejected before any crypto; bad signatures do not consume nonces', async () => {
    const h = await sign();
    expect(await verify({ ...h, 'x-someone-signature': h['x-someone-signature'].toUpperCase() })).toEqual({ ok: false, reason: 'MALFORMED_HEADERS' });
    expect(await verify({ ...h, 'x-someone-signature': h['x-someone-signature'].slice(2) })).toEqual({ ok: false, reason: 'MALFORMED_HEADERS' });
    expect(await verify({ ...h, 'x-someone-nonce': 'not-a-uuid' })).toEqual({ ok: false, reason: 'MALFORMED_HEADERS' });
    const { 'x-someone-key-id': _drop, ...noKey } = h;
    expect(await verify(noKey)).toEqual({ ok: false, reason: 'MISSING_HEADERS' });
    const consumed: string[] = [];
    const flipped = h['x-someone-signature'].replace(/^./, (c) => (c === '0' ? '1' : '0'));
    expect(await verify({ ...h, 'x-someone-signature': flipped }, { consumeNonce: async (_k, n) => (consumed.push(n), true) }))
      .toEqual({ ok: false, reason: 'BAD_SIGNATURE' });
    expect(consumed).toEqual([]);
  });

  it('nonce retention covers the whole validity window', () => {
    expect(NONCE_RETENTION_SECONDS).toBeGreaterThanOrEqual(Math.max(600, 2 * MAX_SKEW_SECONDS));
  });

  it('refuses to sign with a missing/short secret or malformed key id', async () => {
    await expect(sign({ secret: '' })).rejects.toThrow();
    await expect(sign({ secret: 'short' })).rejects.toThrow();
    await expect(sign({ keyId: 'Prod_KEY' })).rejects.toThrow();
  });
});
