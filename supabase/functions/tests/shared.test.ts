import { assert, assertEquals, assertThrows } from '@std/assert';
import { ageOn, isRealDate, todayInIndia } from '../_shared/age.ts';
import { ConfigError, loadConfig } from '../_shared/config.ts';
import { appError, fromDbError } from '../_shared/errors.ts';
import { handler, type Rpc, withIdempotency } from '../_shared/http.ts';
import { createLogger, redact } from '../_shared/log.ts';
import { createProviders, fakeProviders } from '../_shared/providers/registry.ts';
import { z } from 'zod';
import { readJson } from '../_shared/http.ts';

const baseEnv: Record<string, string> = {
  APP_ENV: 'local',
  SUPABASE_URL: 'http://127.0.0.1:54321',
  SUPABASE_ANON_KEY: 'anon-placeholder-not-a-real-key',
  SUPABASE_SERVICE_ROLE_KEY: 'service-placeholder-not-a-real-key',
};
const env = (over: Record<string, string> = {}) => (k: string) => ({ ...baseEnv, ...over })[k];

// ---------------------------------------------------------------- config / providers
Deno.test('config: local defaults every provider to fake', () => {
  const c = loadConfig(env());
  assertEquals(Object.values(c.providers), ['fake', 'fake', 'fake', 'fake', 'fake']);
  const p = createProviders(c);
  assert(p.rtc.fake && p.payments.fake);
});

Deno.test('config: production refuses fake providers', () => {
  const e = assertThrows(
    () => loadConfig(env({ APP_ENV: 'production', SUPABASE_URL: 'https://x.supabase.co' })),
    ConfigError,
  );
  assertEquals(e.problems.length, 5);
  assert(e.problems.every((p) => p.includes('fake provider refused in production')));
});

Deno.test('config: staging refuses a single fake provider', () => {
  const e = assertThrows(() =>
    loadConfig(env({
      APP_ENV: 'staging',
      SUPABASE_URL: 'https://x.supabase.co',
      RTC_PROVIDER: 'livekit',
      RECORDING_PROVIDER: 'livekit-egress',
      STORAGE_PROVIDER: 'r2',
      PAYMENTS_PROVIDER: 'fake',
      NOTIFICATIONS_PROVIDER: 'fcm',
    })), ConfigError);
  assertEquals(e.problems, ['PAYMENTS_PROVIDER: fake provider refused in staging']);
});

Deno.test('config: production refuses wildcard CORS and plain http', () => {
  const e = assertThrows(() =>
    loadConfig(env({
      APP_ENV: 'production',
      ALLOWED_ORIGINS: '*',
      RTC_PROVIDER: 'livekit',
      RECORDING_PROVIDER: 'livekit-egress',
      STORAGE_PROVIDER: 'r2',
      PAYMENTS_PROVIDER: 'razorpay',
      NOTIFICATIONS_PROVIDER: 'fcm',
    })), ConfigError);
  assertEquals(e.problems.length, 2);
});

Deno.test('config: missing or unknown values are reported by name, never by value', () => {
  const e = assertThrows(
    () => loadConfig(env({ APP_ENV: 'prod', SUPABASE_SERVICE_ROLE_KEY: '' })),
    ConfigError,
  );
  assert(e.problems.some((p) => p.startsWith('APP_ENV')));
  assert(e.problems.some((p) => p.startsWith('SUPABASE_SERVICE_ROLE_KEY')));
  assert(!e.message.includes('placeholder'));
});

Deno.test('providers: fakes cannot be constructed for production even if config is bypassed', () => {
  const c = loadConfig(env());
  assertThrows(() => fakeProviders({ ...c, appEnv: 'production' }), Error, 'refused in production');
});

Deno.test('providers: fake results are labelled', async () => {
  const p = createProviders(loadConfig(env()));
  assertEquals((await p.rtc.issueToken({ room: 'r', identity: 'i', ttlSeconds: 60 })).fake, true);
  assert((await p.payments.createOrder({ amountPaise: 100, receipt: 'r' })).orderId.startsWith('FAKE-'));
});

Deno.test('providers: real kinds are not implemented in phase 1 and fail loudly', () => {
  const c = loadConfig(env({ RTC_PROVIDER: 'livekit' }));
  assertThrows(() => createProviders(c), Error, 'not implemented');
});

// ---------------------------------------------------------------- errors
Deno.test('errors: only catalogued P0001 codes are passed through', () => {
  assertEquals(fromDbError({ code: 'P0001', message: 'MFA_REQUIRED' }).code, 'MFA_REQUIRED');
  assertEquals(fromDbError({ code: 'P0001', message: 'MFA_REQUIRED' }).status, 403);
  assertEquals(fromDbError({ code: 'P0001', message: 'some raw text from SQL' }).code, 'INTERNAL');
  assertEquals(fromDbError({ code: '23505', message: 'duplicate key value violates "x"' }).code, 'INTERNAL');
  assertEquals(
    fromDbError({ code: '42501', message: 'permission denied for table profiles' }).code,
    'FORBIDDEN',
  );
  assertEquals(appError('NOT_A_CODE').code, 'INTERNAL');
});

// ---------------------------------------------------------------- logging
Deno.test('log: sensitive keys and embedded tokens are redacted', () => {
  const r = redact({
    password: 'hunter2',
    access_token: 'abc',
    nested: { email: 'a@b.co', date_of_birth: '1990-01-01' },
    recording_url: 'https://r2/x',
    note: 'user a@b.co sent eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0In0.c2lnbmF0dXJlMTIz',
    count: 3,
  }) as Record<string, unknown>;
  assertEquals(r.password, '[redacted]');
  assertEquals(r.access_token, '[redacted]');
  assertEquals((r.nested as Record<string, unknown>).email, '[redacted]');
  assertEquals((r.nested as Record<string, unknown>).date_of_birth, '[redacted]');
  assertEquals(r.recording_url, '[redacted]');
  assertEquals(r.note, 'user [email] sent [jwt]');
  assertEquals(r.count, 3);
});

Deno.test('log: logger output never contains a password', () => {
  const lines: string[] = [];
  createLogger({ fn: 't' }, (l) => lines.push(l)).info('x', { password: 'S3cret-pass!' });
  assert(!lines[0].includes('S3cret-pass!'));
});

// ---------------------------------------------------------------- age
Deno.test('age: computed on the Indian calendar day', () => {
  // 2026-12-13T20:00Z is already 2026-12-14 in India (UTC+05:30).
  assertEquals(todayInIndia(new Date('2026-12-13T20:00:00Z')), '2026-12-14');
  assertEquals(ageOn('2008-12-14', '2026-12-14'), 18);
  assertEquals(ageOn('2008-12-15', '2026-12-14'), 17);
  assertEquals(ageOn('2008-02-29', '2026-02-28'), 17);
  assert(isRealDate('2000-02-29') && !isRealDate('2001-02-29') && !isRealDate('2001-13-01'));
});

// ---------------------------------------------------------------- envelope / handler
Deno.test('handler: wraps success in the standard envelope with a request id', async () => {
  const h = handler(
    { name: 't', methods: ['POST'], allowedOrigins: [], logSink: () => {} },
    () => Promise.resolve({ data: { a: 1 } }),
  );
  const res = await h(new Request('http://x/', { method: 'POST' }));
  const body = await res.json();
  assertEquals(res.status, 200);
  assertEquals(body.success, true);
  assertEquals(body.data, { a: 1 });
  assert(/^[0-9a-f-]{36}$/.test(body.requestId));
  assertEquals(res.headers.get('x-request-id'), body.requestId);
  assertEquals(res.headers.get('cache-control'), 'no-store');
});

Deno.test('handler: unexpected errors become INTERNAL without leaking the message', async () => {
  const lines: string[] = [];
  const h = handler(
    { name: 't', methods: ['POST'], allowedOrigins: [], logSink: (l) => lines.push(l) },
    () => {
      throw new Error('connection to db at 10.0.0.5 failed: password authentication failed for user x');
    },
  );
  const res = await h(new Request('http://x/', { method: 'POST' }));
  const text = await res.text();
  assertEquals(res.status, 500);
  assert(!text.includes('10.0.0.5') && !text.includes('password'));
  assertEquals(JSON.parse(text).error, {
    code: 'INTERNAL',
    message: 'Something went wrong on our side. Please try again.',
    retryable: true,
  });
  assert(!lines.join('').includes('10.0.0.5'));
});

Deno.test('handler: wrong method, CORS preflight and origin allow-list', async () => {
  const h = handler(
    { name: 't', methods: ['POST'], allowedOrigins: ['http://ok.test'], logSink: () => {} },
    () => Promise.resolve({ data: null }),
  );
  assertEquals((await h(new Request('http://x/', { method: 'GET' }))).status, 405);
  const pre = await h(new Request('http://x/', { method: 'OPTIONS', headers: { origin: 'http://ok.test' } }));
  assertEquals(pre.status, 204);
  assertEquals(pre.headers.get('access-control-allow-origin'), 'http://ok.test');
  const bad = await h(
    new Request('http://x/', { method: 'OPTIONS', headers: { origin: 'http://evil.test' } }),
  );
  assertEquals(bad.headers.get('access-control-allow-origin'), null);
});

Deno.test('readJson: validation errors list paths and codes, never values', async () => {
  const S = z.object({ email: z.string().email(), age: z.number() }).strict();
  try {
    await readJson(
      new Request('http://x/', { method: 'POST', body: JSON.stringify({ email: 'secret-value', extra: 1 }) }),
      S,
    );
    throw new Error('expected failure');
  } catch (e) {
    const err = e as ReturnType<typeof appError>;
    assertEquals(err.code, 'VALIDATION_FAILED');
    assert(!JSON.stringify(err.details).includes('secret-value'));
  }
});

Deno.test('readJson: body over 16 KiB refused', async () => {
  const big = JSON.stringify({ x: 'a'.repeat(17000) });
  try {
    await readJson(new Request('http://x/', { method: 'POST', body: big }), z.object({ x: z.string() }));
    throw new Error('expected failure');
  } catch (e) {
    assertEquals((e as ReturnType<typeof appError>).code, 'PAYLOAD_TOO_LARGE');
  }
});

// ---------------------------------------------------------------- idempotency
function fakeIdemDb() {
  const store = new Map<string, { hash: string; status: string; response?: unknown; http?: number }>();
  const calls: string[] = [];
  const db: Rpc = {
    rpc(fn, a = {}) {
      calls.push(fn);
      const k = `${a.p_scope}|${a.p_subject}|${a.p_key}`;
      const ok = (data: unknown) => Promise.resolve({ data, error: null });
      if (fn === 'idempotency_begin') {
        const r = store.get(k);
        if (!r) {
          store.set(k, { hash: a.p_request_hash as string, status: 'IN_PROGRESS' });
          return ok({ state: 'NEW' });
        }
        if (r.hash !== a.p_request_hash) return ok({ state: 'MISMATCH' });
        if (r.status === 'COMPLETED') {
          return ok({ state: 'REPLAY', response: r.response, http_status: r.http });
        }
        return ok({ state: 'IN_PROGRESS' });
      }
      if (fn === 'idempotency_complete') {
        const r = store.get(k)!;
        Object.assign(r, { status: 'COMPLETED', response: a.p_response, http: a.p_http_status });
        return ok(null);
      }
      if (fn === 'idempotency_abandon') {
        store.delete(k);
        return ok(null);
      }
      return Promise.resolve({ data: null, error: { code: 'X', message: 'unexpected' } });
    },
  };
  return { db, store, calls };
}

const idemReq = (key?: string) =>
  new Request('http://x/', { method: 'POST', headers: key ? { 'idempotency-key': key } : {} });

Deno.test('idempotency: runs once, replays, refuses a different body', async () => {
  const { db } = fakeIdemDb();
  let runs = 0;
  const fn = () => Promise.resolve({ status: 201, data: { n: ++runs } });
  const key = 'abcdefghijklmnop0001';
  const a = await withIdempotency(db, idemReq(key), 'booking', 'u1', { x: 1 }, fn);
  const b = await withIdempotency(db, idemReq(key), 'booking', 'u1', { x: 1 }, fn);
  assertEquals(runs, 1);
  assertEquals(a.data, { n: 1 });
  assertEquals(b.data, { n: 1 });
  assertEquals(b.status, 201);
  assertEquals(b.headers?.['idempotent-replay'], 'true');
  try {
    await withIdempotency(db, idemReq(key), 'booking', 'u1', { x: 2 }, fn);
    throw new Error('expected failure');
  } catch (e) {
    assertEquals((e as ReturnType<typeof appError>).code, 'IDEMPOTENCY_KEY_REUSED');
  }
});

Deno.test('idempotency: key required and validated', async () => {
  const { db } = fakeIdemDb();
  for (const k of [undefined, 'short', 'has spaces in it......']) {
    try {
      await withIdempotency(db, idemReq(k), 's', 'u', {}, () => Promise.resolve({ data: 1 }));
      throw new Error('expected failure');
    } catch (e) {
      assertEquals((e as ReturnType<typeof appError>).code, 'IDEMPOTENCY_KEY_REQUIRED');
    }
  }
});

Deno.test('idempotency: retryable failure releases the key; definitive failure is remembered', async () => {
  const { db, store } = fakeIdemDb();
  const key = 'abcdefghijklmnop0002';
  try {
    await withIdempotency(
      db,
      idemReq(key),
      's',
      'u',
      {},
      () => Promise.reject(appError('SERVICE_UNAVAILABLE')),
    );
  } catch { /* expected */ }
  assertEquals(store.size, 0);
  const key2 = 'abcdefghijklmnop0003';
  try {
    await withIdempotency(db, idemReq(key2), 's', 'u', {}, () => Promise.reject(appError('FORBIDDEN')));
  } catch { /* expected */ }
  const again = await withIdempotency(
    db,
    idemReq(key2),
    's',
    'u',
    {},
    () => Promise.resolve({ data: 'ran' }),
  );
  assertEquals(again.data, { error: 'FORBIDDEN' });
  assertEquals(again.status, 403);
});

Deno.test('cors: only allow-listed origins are echoed; others get no allow-origin header', async () => {
  const h = handler(
    { name: 't', methods: ['GET'], allowedOrigins: ['https://admin.example.test'], logSink: () => {} },
    () => Promise.resolve({ data: { ok: true } }),
  );
  const pre = (origin: string) =>
    h(
      new Request('http://x/', {
        method: 'OPTIONS',
        headers: { origin, 'access-control-request-method': 'POST' },
      }),
    );
  const allowed = await pre('https://admin.example.test');
  assertEquals(allowed.status, 204);
  assertEquals(allowed.headers.get('access-control-allow-origin'), 'https://admin.example.test');
  const denied = await pre('https://evil.example.test');
  assertEquals(denied.headers.get('access-control-allow-origin'), null);
  const get = await h(new Request('http://x/', { headers: { origin: 'https://evil.example.test' } }));
  assertEquals(get.headers.get('access-control-allow-origin'), null);
  assertEquals(get.headers.get('vary'), 'Origin');
});
