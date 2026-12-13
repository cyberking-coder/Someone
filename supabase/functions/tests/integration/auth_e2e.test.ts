// End-to-end auth flows against the LOCAL Supabase stack (supabase start), including the
// Mailpit inbox for verification emails. Run with scripts/test-integration.sh, which supplies
// local keys from `supabase status`. Never point this at a hosted project.
import { assert, assertEquals, assertNotEquals } from '@std/assert';
import { createClient, type SupabaseClient } from '@supabase/supabase-js';
import pg from 'pg';

const API = Deno.env.get('IT_API_URL') ?? '';
const ANON = Deno.env.get('IT_ANON_KEY') ?? '';
const SERVICE = Deno.env.get('IT_SERVICE_ROLE_KEY') ?? '';
const MAILPIT = Deno.env.get('IT_MAILPIT_URL') ?? 'http://127.0.0.1:54324';
const DB_URL = Deno.env.get('IT_DB_URL') ?? '';
if (!/^http:\/\/(127\.0\.0\.1|localhost):\d+$/.test(API) || !/@(127\.0\.0\.1|localhost):\d+\//.test(DB_URL)) {
  throw new Error(
    'integration tests run only against a local stack (IT_API_URL must be http://127.0.0.1:<port>)',
  );
}

const RUN = crypto.randomUUID().slice(0, 8);
// Synthetic client address per run so rate-limit windows from earlier runs do not interfere.
// (Local only: see KNOWN_ISSUES on trusting X-Forwarded-For behind the hosted gateway.)
const FAKE_IP = `198.51.100.${Math.floor(Math.random() * 250) + 1}`;
const PASSWORD = `Synthetic-${RUN}-Pw9`;
const opts = { auth: { persistSession: false, autoRefreshToken: false } };
const anon = () => createClient(API, ANON, opts);
const service = createClient(API, SERVICE, opts);

// Direct database access as the owner, standing in for scripts/bootstrap-super-admin.sql and
// for checks that no API role is allowed to make.
async function sql<T = Record<string, unknown>>(text: string, params: unknown[] = []): Promise<T[]> {
  const c = new pg.Client({ connectionString: DB_URL });
  await c.connect();
  try {
    return (await c.query(text, params)).rows as T[];
  } finally {
    await c.end();
  }
}

async function fn(name: string, init: { method?: string; body?: unknown; token?: string; ip?: string } = {}) {
  const res = await fetch(`${API}/functions/v1/${name}`, {
    method: init.method ?? 'POST',
    headers: {
      apikey: ANON,
      authorization: `Bearer ${init.token ?? ANON}`,
      'content-type': 'application/json',
      'x-forwarded-for': init.ip ?? FAKE_IP,
    },
    body: init.body === undefined ? undefined : JSON.stringify(init.body),
  });
  return { status: res.status, body: await res.json() };
}

async function requirements() {
  const r = await fn('app-config', { method: 'GET' });
  assertEquals(r.status, 200);
  return r.body.data.registration.policies.map((p: { id: string }) => p.id) as string[];
}

function regBody(email: string, policies: string[], dob = '1994-03-10') {
  return {
    email,
    password: PASSWORD,
    display_name: 'Synthetic Tester',
    date_of_birth: dob,
    preferred_language: 'en',
    accepted_policy_version_ids: policies,
  };
}

async function mailLink(email: string): Promise<string> {
  for (let i = 0; i < 40; i++) {
    const s = await (await fetch(`${MAILPIT}/api/v1/search?query=${encodeURIComponent(`to:"${email}"`)}`))
      .json();
    if (s.messages?.length) {
      const m = await (await fetch(`${MAILPIT}/api/v1/message/${s.messages[0].ID}`)).json();
      const link = /(http:\/\/[^\s"<>]+\/auth\/v1\/verify\?[^\s"<>]+)/.exec(m.Text ?? m.HTML ?? '');
      if (link) return link[1].replaceAll('&amp;', '&');
    }
    await new Promise((r) => setTimeout(r, 250));
  }
  throw new Error('verification email not received');
}

async function mailCount(email: string): Promise<number> {
  const s = await (await fetch(`${MAILPIT}/api/v1/search?query=${encodeURIComponent(`to:"${email}"`)}`))
    .json();
  return s.messages_count ?? s.messages?.length ?? 0;
}

// RFC 6238 TOTP (SHA-1, 30 s, 6 digits) for the synthetic admin's authenticator.
async function totp(secretB32: string, at = Date.now()): Promise<string> {
  const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
  let bits = '';
  for (const c of secretB32.replace(/=+$/, '').toUpperCase()) {
    bits += alphabet.indexOf(c).toString(2).padStart(5, '0');
  }
  const key = new Uint8Array(Math.floor(bits.length / 8)).map((_, i) =>
    parseInt(bits.slice(i * 8, i * 8 + 8), 2)
  );
  const counter = new DataView(new ArrayBuffer(8));
  counter.setBigUint64(0, BigInt(Math.floor(at / 1000 / 30)));
  const k = await crypto.subtle.importKey('raw', key, { name: 'HMAC', hash: 'SHA-1' }, false, ['sign']);
  const h = new Uint8Array(await crypto.subtle.sign('HMAC', k, counter.buffer));
  const o = h[h.length - 1] & 0xf;
  const n = ((h[o] & 0x7f) << 24) | (h[o + 1] << 16) | (h[o + 2] << 8) | h[o + 3];
  return String(n % 1_000_000).padStart(6, '0');
}

async function signedIn(email: string): Promise<SupabaseClient> {
  const c = anon();
  const { error } = await c.auth.signInWithPassword({ email, password: PASSWORD });
  if (error) throw new Error(`sign-in failed: ${error.code}`);
  return c;
}
const token = async (c: SupabaseClient) => (await c.auth.getSession()).data.session!.access_token;

const customerEmail = `cust-${RUN}@example.test`;
const adminEmail = `admin-${RUN}@example.test`;
let customerId = '';

Deno.test({
  name: 'e2e: app-config labels fake providers and lists draft policies',
  sanitizeOps: false,
  sanitizeResources: false,
}, async () => {
  const r = await fn('app-config', { method: 'GET' });
  assertEquals(r.body.success, true);
  assertEquals(r.body.data.app_env, 'local');
  assertEquals(r.body.data.uses_fake_providers, true);
  assertEquals(r.body.data.registration.policies.length, 2);
  assert(r.body.data.registration.policies.every((p: { is_draft: boolean }) => p.is_draft));
});

Deno.test({
  name: 'e2e: register → unverified sign-in refused → email link → sign in',
  sanitizeOps: false,
  sanitizeResources: false,
}, async () => {
  const policies = await requirements();
  const r = await fn('auth-register', { body: regBody(customerEmail, policies) });
  assertEquals(r.status, 202, JSON.stringify(r.body));
  assertEquals(r.body.data.status, 'VERIFICATION_PENDING');

  // Unverified account cannot sign in.
  const early = await anon().auth.signInWithPassword({ email: customerEmail, password: PASSWORD });
  assertEquals(early.error?.code, 'email_not_confirmed');

  const link = await mailLink(customerEmail);
  const v = await fetch(link, { redirect: 'manual' });
  assertEquals(v.status, 303);
  await v.body?.cancel();
  assert(!(v.headers.get('location') ?? '').includes('error='), 'verification redirect reports no error');

  const c = await signedIn(customerEmail);
  const { data, error } = await c.rpc('get_my_account');
  assertEquals(error, null);
  assertEquals(data.status, 'ACTIVE');
  assertEquals(data.roles, ['CUSTOMER']);
  assertEquals(data.email_verified, true);
  customerId = data.id;
  // Profile row is visible without DOB.
  const p = await c.from('profiles').select('id, display_name, preferred_language').single();
  assertEquals(p.data?.display_name, 'Synthetic Tester');
  const dob = await c.from('profiles').select('date_of_birth');
  assertNotEquals(dob.error, null);
});

Deno.test({
  name: 'e2e: duplicate registration gives the same answer and creates nothing',
  sanitizeOps: false,
  sanitizeResources: false,
}, async () => {
  const policies = await requirements();
  const r = await fn('auth-register', { body: regBody(customerEmail, policies) });
  assertEquals(r.status, 202);
  assertEquals(r.body.data.status, 'VERIFICATION_PENDING');
  const rows = await sql('select count(*)::int as n from auth.users where email = $1', [customerEmail]);
  assertEquals(rows[0].n, 1);
});

Deno.test({
  name: 'e2e: underage refused by the function and by the database when Auth is called directly',
  sanitizeOps: false,
  sanitizeResources: false,
}, async () => {
  const policies = await requirements();
  const kidEmail = `kid-${RUN}@example.test`;
  const r = await fn('auth-register', { body: regBody(kidEmail, policies, '2012-01-01') });
  assertEquals(r.status, 422);
  assertEquals(r.body.error.code, 'UNDERAGE');
  // Bypass the function: call the Auth API directly with an underage DOB.
  const direct = await anon().auth.signUp({
    email: `kid2-${RUN}@example.test`,
    password: PASSWORD,
    options: {
      data: {
        display_name: 'Kid',
        date_of_birth: '2012-01-01',
        preferred_language: 'en',
        accepted_policy_version_ids: policies,
      },
    },
  });
  assertNotEquals(direct.error, null);
  assertEquals(await mailCount(`kid2-${RUN}@example.test`), 0);
  const rows = await sql('select count(*)::int as n from auth.users where email in ($1, $2)', [
    kidEmail,
    `kid2-${RUN}@example.test`,
  ]);
  assertEquals(rows[0].n, 0, 'no underage auth user was created');
});

Deno.test({
  name: 'e2e: role escalation via user metadata has no effect',
  sanitizeOps: false,
  sanitizeResources: false,
}, async () => {
  const c = await signedIn(customerEmail);
  const upd = await c.auth.updateUser({ data: { role: 'SUPER_ADMIN', roles: ['SUPER_ADMIN'] } });
  assertEquals(upd.error, null);
  await c.auth.refreshSession();
  const { data } = await c.rpc('get_my_account');
  assertEquals(data.roles, ['CUSTOMER']);
  const g = await c.rpc('admin_grant_role', {
    p_user: customerId,
    p_role: 'SUPER_ADMIN',
    p_reason: 'escalate',
  });
  assertEquals(g.error?.message, 'MFA_REQUIRED');
  const ins = await c.from('role_assignments').insert({ user_id: customerId, role: 'SUPER_ADMIN' });
  assertNotEquals(ins.error, null);
  const viaFn = await fn('admin-action', {
    token: await token(c),
    body: { action: 'grant_role', user_id: customerId, role: 'SUPER_ADMIN', reason: 'escalate' },
  });
  assertEquals(viaFn.status, 403);
});

Deno.test({
  name: 'e2e: admin needs TOTP MFA (aal2); suspension signs the customer out everywhere',
  sanitizeOps: false,
  sanitizeResources: false,
}, async () => {
  const policies = await requirements();
  // Synthetic admin, created and promoted with server credentials (stands in for the bootstrap script).
  const created = await service.auth.admin.createUser({
    email: adminEmail,
    password: PASSWORD,
    email_confirm: true,
    user_metadata: {
      display_name: 'Synthetic Admin',
      date_of_birth: '1985-01-01',
      preferred_language: 'en',
      accepted_policy_version_ids: policies,
    },
  });
  assertEquals(created.error, null);
  const adminId = created.data.user!.id;
  // The service role has no table privileges: role grants need the owner (bootstrap script).
  const viaService = await service.from('role_assignments').insert({ user_id: adminId, role: 'OPERATIONS' });
  assertNotEquals(viaService.error, null);
  await sql(
    `insert into public.role_assignments (user_id, role, reason) values ($1, 'OPERATIONS', 'integration test bootstrap')`,
    [adminId],
  );

  const admin = await signedIn(adminEmail);
  const noMfa = await fn('admin-action', {
    token: await token(admin),
    body: {
      action: 'set_account_status',
      user_id: customerId,
      status: 'SUSPENDED',
      reason: 'integration test',
    },
  });
  assertEquals(noMfa.status, 403);
  assertEquals(noMfa.body.error.code, 'MFA_REQUIRED');

  const enr = await admin.auth.mfa.enroll({ factorType: 'totp', friendlyName: `it-${RUN}` });
  assertEquals(enr.error, null);
  const wrong = await admin.auth.mfa.challengeAndVerify({ factorId: enr.data!.id, code: '000000' });
  assertNotEquals(wrong.error, null);
  const ok = await admin.auth.mfa.challengeAndVerify({
    factorId: enr.data!.id,
    code: await totp(enr.data!.totp.secret),
  });
  assertEquals(ok.error, null);
  const aal = await admin.auth.mfa.getAuthenticatorAssuranceLevel();
  assertEquals(aal.data?.currentLevel, 'aal2');

  // Customer holds a live session before suspension.
  const cust = await signedIn(customerEmail);
  const sus = await fn('admin-action', {
    token: await token(admin),
    body: {
      action: 'set_account_status',
      user_id: customerId,
      status: 'SUSPENDED',
      reason: 'integration test',
    },
  });
  assertEquals(sus.status, 200, JSON.stringify(sus.body));

  const refreshed = await cust.auth.refreshSession();
  assertNotEquals(refreshed.error, null, 'refresh token revoked');
  const acct = await cust.rpc('get_my_account');
  assertEquals(acct.data?.status, 'SUSPENDED');
  await cust.from('profiles').update({ display_name: 'Changed while suspended' }).eq('id', customerId);
  const still = await sql<{ display_name: string }>(
    'select display_name from public.profiles where id = $1',
    [customerId],
  );
  assertEquals(still[0].display_name, 'Synthetic Tester');

  const back = await fn('admin-action', {
    token: await token(admin),
    body: {
      action: 'set_account_status',
      user_id: customerId,
      status: 'ACTIVE',
      reason: 'integration test done',
    },
  });
  assertEquals(back.status, 200);

  // Emergency switch: registration off then on.
  const off = await fn('admin-action', {
    token: await token(admin),
    body: { action: 'set_feature_flag', key: 'registration', enabled: false, reason: 'integration test' },
  });
  assertEquals(off.status, 200);
  const closed = await fn('auth-register', { body: regBody(`late-${RUN}@example.test`, policies) });
  assertEquals(closed.body.error.code, 'REGISTRATION_CLOSED');
  const on = await fn('admin-action', {
    token: await token(admin),
    body: { action: 'set_feature_flag', key: 'registration', enabled: true, reason: 'integration test' },
  });
  assertEquals(on.status, 200);

  const audit = await sql<{ action: string; request_id: string | null }>(
    'select action, request_id from public.audit_logs where actor_id = $1',
    [adminId],
  );
  assertEquals(audit.length, 4);
  assert(audit.every((a) => a.request_id), 'each admin action carries its request id');
});

Deno.test({
  name: 'e2e: account deletion request and rate limit per email',
  sanitizeOps: false,
  sanitizeResources: false,
}, async () => {
  const c = await signedIn(customerEmail);
  const d = await fn('request-account-deletion', { token: await token(c), body: {} });
  assertEquals(d.status, 200, JSON.stringify(d.body));
  assertEquals(d.body.data.status, 'REQUESTED');
  const again = await fn('request-account-deletion', { token: await token(c), body: {} });
  assertEquals(again.body.data.id, d.body.data.id);
  const cancel = await fn('request-account-deletion', { token: await token(c), body: { action: 'cancel' } });
  assertEquals(cancel.body.data.status, 'CANCELLED');

  const unauth = await fn('request-account-deletion', { body: {} });
  assertEquals(unauth.status, 401);

  const policies = await requirements();
  const e = `rl-${RUN}@example.test`;
  const statuses: number[] = [];
  for (let i = 0; i < 4; i++) {
    statuses.push((await fn('auth-register', { body: regBody(e, policies) })).status);
  }
  // Supabase Auth also refuses a resend to the same address within max_frequency (429), so
  // only the final answer is fixed: the 4th attempt within the hour is always refused.
  assert(statuses.every((s) => s === 202 || s === 429), JSON.stringify(statuses));
  assertEquals(statuses[0], 202);
  assertEquals(statuses[3], 429);
});
