import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { runCleanup, type Env } from '../src/index';
import { signRequest, verifyRequest } from '../src/signing';

const SECRET = 'test-secret-'.padEnd(48, 'x');
const uuid = () => crypto.randomUUID();
const key = () => `recordings/2026/12/12/${uuid()}/${uuid()}.ogg`;

/** In-memory R2 binding double. */
class FakeR2 {
  objects = new Map<string, Uint8Array>();
  failDelete = new Set<string>();
  async delete(k: string) {
    if (this.failDelete.has(k)) throw Object.assign(new Error('boom'), { name: 'R2InternalError' });
    this.objects.delete(k);
  }
  async head(k: string) {
    return this.objects.has(k) ? ({ key: k } as unknown as R2Object) : null;
  }
}

/** Fake backend mirroring poc/sql/002_recording_lifecycle.sql semantics + signature checks. */
class FakeBackend {
  recs = new Map<string, { key: string; status: string; lease?: string; confirmed?: boolean; held?: boolean }>();
  nonces = new Set<string>();
  rejected = 0;
  calls: string[] = [];
  holdOnConfirm = new Set<string>(); // simulate Safety Shield arriving just before confirm

  async handle(req: Request): Promise<Response> {
    const body = await req.text();
    const h = Object.fromEntries(req.headers.entries());
    const v = await verifyRequest(SECRET, body, h, (n) => (this.nonces.has(n) ? true : (this.nonces.add(n), false)));
    if (!v.ok) { this.rejected++; return new Response(JSON.stringify({ success: false, error: { code: v.reason } }), { status: 401 }); }
    const path = new URL(req.url).pathname.split('/').pop()!;
    this.calls.push(path);
    const p = JSON.parse(body);
    const ok = (data: unknown) => new Response(JSON.stringify({ success: true, data, requestId: uuid() }));
    if (path === 'claim-cleanup-jobs') {
      const jobs = [];
      for (const [id, r] of this.recs) {
        if (jobs.length >= p.limit) break;
        if (r.status === 'VERIFIED' && !r.held) { r.status = 'DELETION_PENDING'; r.lease = uuid(); jobs.push({ recording_id: id, bucket: 'b', object_key: r.key, lease: r.lease }); }
      }
      return ok({ jobs });
    }
    const r = this.recs.get(p.recording_id)!;
    if (path === 'confirm-cleanup-job') {
      if (this.holdOnConfirm.has(p.recording_id)) { r.held = true; r.status = 'PRESERVATION_PENDING'; r.lease = undefined; }
      const confirmed = r.status === 'DELETION_PENDING' && r.lease === p.lease && !r.held;
      if (confirmed) r.confirmed = true;
      return ok({ confirmed });
    }
    if (path === 'complete-cleanup-job') {
      if (r.lease !== p.lease) return ok({ result: 'STALE_LEASE' });
      if (p.deleted) { r.status = 'DELETED'; return ok({ result: 'DELETED' }); }
      r.status = 'VERIFIED'; r.lease = undefined; r.confirmed = false;
      return ok({ result: 'RETRY' });
    }
    return new Response('not found', { status: 404 });
  }
}

let r2: FakeR2, backend: FakeBackend, env: Env;
beforeEach(() => {
  r2 = new FakeR2();
  backend = new FakeBackend();
  env = { RECORDINGS: r2 as unknown as R2Bucket, BACKEND_URL: 'https://backend.test/functions/v1', WORKER_BACKEND_SECRET: SECRET };
  vi.stubGlobal('fetch', (input: RequestInfo, init?: RequestInit) => backend.handle(new Request(input, init)));
  vi.spyOn(console, 'log').mockImplementation(() => {});
  vi.spyOn(console, 'error').mockImplementation(() => {});
});
afterEach(() => vi.unstubAllGlobals());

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

describe('recording cleanup worker', () => {
  it('deletes expired recordings, verifies with head(), reports to backend', async () => {
    seed(3);
    const tally = await runCleanup(env);
    expect(tally.DELETED).toBe(3);
    expect(r2.objects.size).toBe(0);
    expect([...backend.recs.values()].every((r) => r.status === 'DELETED')).toBe(true);
    expect(backend.rejected).toBe(0);
  });

  it('skips deletion when an evidence hold arrives before confirmation (preservation wins)', async () => {
    const [held, normal] = seed(2);
    backend.holdOnConfirm.add(held);
    const tally = await runCleanup(env);
    expect(tally.SKIPPED_HOLD).toBe(1);
    expect(tally.DELETED).toBe(1);
    expect(r2.objects.has(backend.recs.get(held)!.key)).toBe(true);
    expect(backend.recs.get(held)!.status).toBe('PRESERVATION_PENDING');
    expect(backend.recs.get(normal)!.status).toBe('DELETED');
  });

  it('R2 failure is reported as retryable and the object is retried next run', async () => {
    const [id] = seed(1);
    r2.failDelete.add(backend.recs.get(id)!.key);
    expect((await runCleanup(env)).RETRY).toBe(1);
    expect(backend.recs.get(id)!.status).toBe('VERIFIED');
    r2.failDelete.clear();
    expect((await runCleanup(env)).DELETED).toBe(1);
  });

  it('refuses to delete keys outside the recordings/ namespace', async () => {
    const id = uuid();
    r2.objects.set('evidence/x/y.ogg', new Uint8Array([1]));
    backend.recs.set(id, { key: 'evidence/x/y.ogg', status: 'VERIFIED' });
    const tally = await runCleanup(env);
    expect(tally.DELETED).toBe(0);
    expect(r2.objects.has('evidence/x/y.ogg')).toBe(true);
    expect(backend.calls).not.toContain('confirm-cleanup-job');
  });

  it('caps jobs per run to stay within Free-plan subrequest limits', async () => {
    seed(30);
    const before = backend.calls.length;
    const tally = await runCleanup(env);
    expect(tally.DELETED).toBe(12);
    expect(backend.calls.length - before).toBeLessThanOrEqual(1 + 12 * 2); // + 24 R2 binding ops = 49 ≤ 50
  });

  it('does not log object keys', async () => {
    seed(2);
    await runCleanup(env);
    const logged = JSON.stringify((console.log as any).mock.calls) + JSON.stringify((console.error as any).mock.calls);
    expect(logged).not.toMatch(/recordings\//);
  });
});

describe('request signing', () => {
  it('accepts a valid signature once and rejects replay', async () => {
    const seen = new Set<string>();
    const s = (n: string) => (seen.has(n) ? true : (seen.add(n), false));
    const h = await signRequest(SECRET, '{"a":1}');
    expect(await verifyRequest(SECRET, '{"a":1}', h, s)).toEqual({ ok: true });
    expect(await verifyRequest(SECRET, '{"a":1}', h, s)).toEqual({ ok: false, reason: 'REPLAY' });
  });
  it('rejects tampered body, wrong secret and stale timestamps', async () => {
    const h = await signRequest(SECRET, '{"a":1}');
    expect((await verifyRequest(SECRET, '{"a":2}', h, () => false)).ok).toBe(false);
    expect((await verifyRequest('other-secret'.padEnd(40, 'y'), '{"a":1}', h, () => false)).ok).toBe(false);
    const old = await signRequest(SECRET, '{}', Math.floor(Date.now() / 1000) - 3600);
    expect(await verifyRequest(SECRET, '{}', old, () => false)).toEqual({ ok: false, reason: 'STALE' });
  });
  it('refuses to sign with a missing/short secret', async () => {
    await expect(signRequest('', '{}')).rejects.toThrow();
  });
});
