import { assert, assertEquals } from '@std/assert';
import { createAdminHandler } from '../admin-action/handler.ts';
import { createRegisterHandler, type RegisterDeps } from '../auth-register/handler.ts';
import { createDeletionHandler } from '../request-account-deletion/handler.ts';
import type { Rpc } from '../_shared/http.ts';

const POLICIES = [
  { id: '11111111-1111-4111-8111-111111111111' },
  { id: '22222222-2222-4222-8222-222222222222' },
];

type RpcLog = { fn: string; args?: Record<string, unknown> }[];

function fakeDb(
  overrides: Record<string, (args?: Record<string, unknown>) => unknown> = {},
  log: RpcLog = [],
): Rpc {
  return {
    rpc(fn, args) {
      log.push({ fn, args });
      if (fn in overrides) {
        const v = overrides[fn](args);
        if (v && typeof v === 'object' && 'error' in (v as Record<string, unknown>)) {
          return Promise.resolve({
            data: null,
            error: (v as { error: { code: string; message: string } }).error,
          });
        }
        return Promise.resolve({ data: v, error: null });
      }
      if (fn === 'rate_limit_hit') {
        return Promise.resolve({ data: { allowed: true, retry_after_s: 0 }, error: null });
      }
      if (fn === 'get_registration_requirements') {
        return Promise.resolve({ data: { registration_open: true, policies: POLICIES }, error: null });
      }
      return Promise.resolve({ data: null, error: null });
    },
  };
}

const validBody = {
  email: 'Person@Example.TEST',
  password: 'Correct-horse-9',
  display_name: 'Asha',
  date_of_birth: '1995-06-01',
  preferred_language: 'hinglish',
  accepted_policy_version_ids: POLICIES.map((p) => p.id),
};

function registerWith(over: Partial<RegisterDeps> = {}, signUpStatus = 200, errorCode?: string) {
  const signUps: unknown[] = [];
  const h = createRegisterHandler({
    allowedOrigins: [],
    serviceDb: fakeDb(),
    signUp: (i) => {
      signUps.push(i);
      return Promise.resolve({ status: signUpStatus, errorCode });
    },
    now: () => new Date('2026-12-14T06:00:00Z'),
    logSink: () => {},
    ...over,
  });
  return { h, signUps };
}

const post = (body: unknown, headers: Record<string, string> = {}) =>
  new Request('http://x/', {
    method: 'POST',
    body: JSON.stringify(body),
    headers: { 'x-forwarded-for': '203.0.113.9', ...headers },
  });

Deno.test('register: valid adult registration returns VERIFICATION_PENDING and normalises email', async () => {
  const { h, signUps } = registerWith();
  const res = await h(post(validBody));
  const body = await res.json();
  assertEquals(res.status, 202);
  assertEquals(body, { success: true, data: { status: 'VERIFICATION_PENDING' }, requestId: body.requestId });
  const s = signUps[0] as { email: string; data: Record<string, unknown> };
  assertEquals(s.email, 'person@example.test');
  assertEquals(s.data.preferred_language, 'hinglish');
  assert(!('password' in s.data));
});

Deno.test('register: existing email gets the same answer (no enumeration)', async () => {
  const { h } = registerWith({}, 422, 'user_already_exists');
  const res = await h(post(validBody));
  assertEquals(res.status, 202);
  assertEquals((await res.json()).data.status, 'VERIFICATION_PENDING');
});

Deno.test('register: underage refused before reaching Auth (IST calendar)', async () => {
  const { h, signUps } = registerWith();
  // 18th birthday is 2026-12-15; "today" in India is 2026-12-14.
  const res = await h(post({ ...validBody, date_of_birth: '2008-12-15' }));
  assertEquals(res.status, 422);
  assertEquals((await res.json()).error.code, 'UNDERAGE');
  assertEquals(signUps.length, 0);
  const ok = await registerWith().h(post({ ...validBody, date_of_birth: '2008-12-14' }));
  assertEquals(ok.status, 202);
});

Deno.test('register: invalid inputs are field errors without values', async () => {
  const { h } = registerWith();
  for (
    const bad of [
      { ...validBody, email: 'not-an-email' },
      { ...validBody, password: 'alllowercase1' },
      { ...validBody, password: 'Short1' },
      { ...validBody, display_name: '<b>x</b>' },
      { ...validBody, date_of_birth: '2001-02-29' },
      { ...validBody, preferred_language: 'fr' },
      { ...validBody, role: 'SUPER_ADMIN' },
    ]
  ) {
    const res = await h(post(bad));
    const body = await res.json();
    assertEquals(res.status, 422, JSON.stringify(body.error));
    assertEquals(body.error.code, 'VALIDATION_FAILED');
    assert(!JSON.stringify(body).includes('alllowercase1'));
  }
});

Deno.test('register: policies must match the current versions', async () => {
  const { h } = registerWith();
  const res = await h(post({ ...validBody, accepted_policy_version_ids: [POLICIES[0].id] }));
  assertEquals((await res.json()).error.code, 'POLICY_ACCEPTANCE_REQUIRED');
});

Deno.test('register: registration switch off', async () => {
  const { h } = registerWith({
    serviceDb: fakeDb({
      get_registration_requirements: () => ({ registration_open: false, policies: POLICIES }),
    }),
  });
  const res = await h(post(validBody));
  assertEquals(res.status, 403);
  assertEquals((await res.json()).error.code, 'REGISTRATION_CLOSED');
});

Deno.test('register: rate limited with Retry-After', async () => {
  const { h } = registerWith({
    serviceDb: fakeDb({ rate_limit_hit: () => ({ allowed: false, retry_after_s: 42 }) }),
  });
  const res = await h(post(validBody));
  assertEquals(res.status, 429);
  assertEquals(res.headers.get('retry-after'), '42');
  assertEquals((await res.json()).error.retryable, true);
});

Deno.test('register: Auth errors map to safe codes', async () => {
  const cases: [number, string | undefined, number, string][] = [
    [422, 'weak_password', 422, 'WEAK_PASSWORD'],
    [429, 'over_email_send_rate_limit', 429, 'RATE_LIMITED'],
    [500, 'unexpected_failure', 502, 'REGISTRATION_FAILED'],
    [500, undefined, 502, 'REGISTRATION_FAILED'],
  ];
  for (const [st, code, wantStatus, wantCode] of cases) {
    const res = await registerWith({}, st, code).h(post(validBody));
    assertEquals(res.status, wantStatus);
    assertEquals((await res.json()).error.code, wantCode);
  }
});

// ---------------------------------------------------------------- authenticated functions
function jwt(claims: Record<string, unknown>) {
  const b = (o: unknown) =>
    btoa(JSON.stringify(o)).replace(/=+$/, '').replace(/\+/g, '-').replace(/\//g, '_');
  return `${b({ alg: 'HS256' })}.${b(claims)}.c2lnbmF0dXJlLXBsYWNlaG9sZGVy`;
}
const USER = '33333333-3333-4333-8333-333333333333';
const verifierFor = (id: string | null) => ({
  getUser: (_t: string) =>
    Promise.resolve({ data: { user: id ? { id } : null }, error: id ? null : new Error('bad') }),
});

Deno.test('deletion: requires a verified caller', async () => {
  const h = createDeletionHandler({
    allowedOrigins: [],
    verifier: verifierFor(null),
    serviceDb: fakeDb(),
    userDb: () => fakeDb(),
    logSink: () => {},
  });
  assertEquals((await h(post({}))).status, 401);
  assertEquals((await h(post({}, { authorization: 'Bearer ' + jwt({ sub: USER }) }))).status, 401);
});

Deno.test('deletion: forwards to the database as the caller', async () => {
  const log: RpcLog = [];
  const h = createDeletionHandler({
    allowedOrigins: [],
    verifier: verifierFor(USER),
    serviceDb: fakeDb(),
    userDb: () => fakeDb({ request_account_deletion: () => ({ id: 'r1', status: 'REQUESTED' }) }, log),
    logSink: () => {},
  });
  const res = await h(post({}, { authorization: 'Bearer ' + jwt({ sub: USER, aal: 'aal1' }) }));
  assertEquals(res.status, 200);
  assertEquals((await res.json()).data.status, 'REQUESTED');
  assertEquals(log[0].fn, 'request_account_deletion');
});

Deno.test('deletion: token whose subject differs from the verified user is refused', async () => {
  const h = createDeletionHandler({
    allowedOrigins: [],
    verifier: verifierFor(USER),
    serviceDb: fakeDb(),
    userDb: () => fakeDb(),
    logSink: () => {},
  });
  const res = await h(post({}, { authorization: 'Bearer ' + jwt({ sub: 'someone-else' }) }));
  assertEquals(res.status, 401);
});

Deno.test('admin-action: aal1 refused before touching the database', async () => {
  const log: RpcLog = [];
  const h = createAdminHandler({
    allowedOrigins: [],
    verifier: verifierFor(USER),
    serviceDb: fakeDb({}, log),
    userDb: () => fakeDb({}, log),
    logSink: () => {},
  });
  const res = await h(
    post({ action: 'set_feature_flag', key: 'free_trials', enabled: true, reason: 'test it' }, {
      authorization: 'Bearer ' + jwt({ sub: USER, aal: 'aal1' }),
    }),
  );
  assertEquals(res.status, 403);
  assertEquals((await res.json()).error.code, 'MFA_REQUIRED');
  assertEquals(log.length, 0);
});

Deno.test('admin-action: database refusal is mapped, request id passed for the audit log', async () => {
  const log: RpcLog = [];
  const h = createAdminHandler({
    allowedOrigins: [],
    verifier: verifierFor(USER),
    serviceDb: fakeDb(),
    userDb: () =>
      fakeDb({ admin_grant_role: () => ({ error: { code: 'P0001', message: 'FORBIDDEN' } }) }, log),
    logSink: () => {},
  });
  const res = await h(
    post({ action: 'grant_role', user_id: USER, role: 'SUPER_ADMIN', reason: 'promote' }, {
      authorization: 'Bearer ' + jwt({ sub: USER, aal: 'aal2' }),
    }),
  );
  const body = await res.json();
  assertEquals(res.status, 403);
  assertEquals(body.error.code, 'FORBIDDEN');
  assertEquals(log[0].args?.p_request_id, body.requestId);
});

Deno.test('admin-action: unknown actions and flags are validation errors', async () => {
  const h = createAdminHandler({
    allowedOrigins: [],
    verifier: verifierFor(USER),
    serviceDb: fakeDb(),
    userDb: () => fakeDb(),
    logSink: () => {},
  });
  const auth = { authorization: 'Bearer ' + jwt({ sub: USER, aal: 'aal2' }) };
  for (
    const b of [
      { action: 'drop_database' },
      { action: 'set_feature_flag', key: 'everything', enabled: true, reason: 'abc' },
      { action: 'set_account_status', user_id: USER, status: 'DELETED', reason: 'abc' },
    ]
  ) {
    assertEquals((await h(post(b, auth))).status, 422);
  }
});
