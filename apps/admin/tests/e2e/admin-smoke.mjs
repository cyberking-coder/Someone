// Browser smoke test for the admin dashboard against the LOCAL Supabase stack only.
// Run via scripts/test-admin-smoke.sh. Synthetic data only; never point this at a hosted project.
import { execFileSync } from 'node:child_process';
import { createHmac, randomUUID } from 'node:crypto';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const { chromium } = require('playwright');

const API = process.env.IT_API_URL;
const ANON = process.env.IT_ANON_KEY;
const MAILPIT = process.env.IT_MAILPIT_URL ?? 'http://127.0.0.1:54324';
const ADMIN_URL = process.env.ADMIN_URL ?? 'http://127.0.0.1:4173';
const DB_URL = process.env.IT_DB_URL;
for (const u of [API, ADMIN_URL, MAILPIT, DB_URL]) {
  const host = u ? new URL(u).hostname : '';
  if (host !== '127.0.0.1' && host !== 'localhost') throw new Error('Refusing to run against a non-local target');
}

const PASSWORD = 'Synthetic-Pass-1234';
const email = `admin-smoke-${randomUUID().slice(0, 8)}@example.test`;
const failures = [];
const check = (name, ok) => {
  console.log(`${ok ? 'PASS' : 'FAIL'}  ${name}`);
  if (!ok) failures.push(name);
};

function totp(secretB32, at = Date.now()) {
  const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
  let bits = '';
  for (const c of secretB32.replace(/=+$/, '').toUpperCase()) bits += alphabet.indexOf(c).toString(2).padStart(5, '0');
  const key = Buffer.from(Array.from({ length: Math.floor(bits.length / 8) }, (_, i) => parseInt(bits.slice(i * 8, i * 8 + 8), 2)));
  const counter = Buffer.alloc(8);
  counter.writeBigUInt64BE(BigInt(Math.floor(at / 1000 / 30)));
  const h = createHmac('sha1', key).update(counter).digest();
  const o = h[h.length - 1] & 0xf;
  const n = ((h[o] & 0x7f) << 24) | (h[o + 1] << 16) | (h[o + 2] << 8) | h[o + 3];
  return String(n % 1_000_000).padStart(6, '0');
}

async function fn(name, init = {}) {
  const r = await fetch(`${API}/functions/v1/${name}`, {
    ...init,
    headers: { apikey: ANON, 'content-type': 'application/json', ...(init.headers ?? {}) },
  });
  return { status: r.status, body: await r.json() };
}

async function mailLink(to) {
  for (let i = 0; i < 40; i++) {
    const s = await (await fetch(`${MAILPIT}/api/v1/search?query=${encodeURIComponent(`to:"${to}"`)}`)).json();
    if (s.messages?.length) {
      const m = await (await fetch(`${MAILPIT}/api/v1/message/${s.messages[0].ID}`)).json();
      const link = /(http:\/\/[^\s"<>]+\/auth\/v1\/verify\?[^\s"<>]+)/.exec(m.Text ?? m.HTML ?? '');
      if (link) return link[1].replaceAll('&amp;', '&');
    }
    await new Promise((r) => setTimeout(r, 250));
  }
  throw new Error('verification email not received');
}

// 1. Create a verified synthetic account and make it SUPER_ADMIN with the bootstrap script.
const cfg = await fn('app-config', { method: 'GET' });
const policies = cfg.body.data.registration.policies.map((p) => p.id);
const reg = await fn('auth-register', {
  method: 'POST',
  body: JSON.stringify({ email, password: PASSWORD, display_name: 'Smoke Admin', date_of_birth: '1990-01-01', preferred_language: 'en', accepted_policy_version_ids: policies }),
});
check('registration accepted (202)', reg.status === 202);
const verify = await fetch(await mailLink(email), { redirect: 'manual' });
check('email verified via Mailpit link', verify.status === 303 || verify.status === 302);
execFileSync('psql', [DB_URL, '-q', '-v', `email=${email}`, '-f', 'scripts/bootstrap-super-admin.sql'], { stdio: 'pipe' });

// 2. Drive the dashboard.
const browser = await chromium.launch();
const page = await browser.newPage();
const consoleErrors = [];
const httpFailures = [];
page.on('response', (r) => r.status() >= 400 && httpFailures.push(`${r.status()} ${r.request().method()} ${new URL(r.url()).pathname}`));
page.on('console', (m) => m.type() === 'error' && consoleErrors.push(m.text()));
try {
  await page.goto(ADMIN_URL);
  check('environment banner shown', await page.getByRole('note').filter({ hasText: 'LOCAL ENVIRONMENT' }).isVisible());
  await page.getByLabel('Email').fill(email);
  await page.getByLabel('Password').fill('wrong-password-123');
  await page.getByRole('button', { name: 'Sign in' }).click();
  await page.getByRole('alert').waitFor();
  check('wrong password shows a generic error', !/user|exist|found/i.test(await page.getByRole('alert').innerText()));

  await page.getByLabel('Password').fill(PASSWORD);
  await page.getByRole('button', { name: 'Sign in' }).click();
  await page.getByRole('heading', { name: 'Set up two-step verification' }).waitFor();
  check('aal1 admin is sent to TOTP enrolment, not the app', !(await page.getByRole('navigation').count()));

  await page.getByRole('button', { name: 'Start setup' }).click();
  await page.getByRole('img', { name: /QR code/ }).waitFor();
  const secret = (await page.locator('code').innerText()).trim();
  await page.getByLabel('Authenticator code').fill(totp(secret));
  await page.getByRole('button', { name: 'Confirm and continue' }).click();
  await page.getByRole('heading', { name: 'Overview', level: 1 }).waitFor();
  check('aal2 admin reaches the dashboard', true);

  await page.getByRole('link', { name: 'Settings' }).click();
  await page.getByRole('button', { name: 'Turn off Maintenance mode' }).or(page.getByRole('button', { name: 'Turn on Maintenance mode' })).waitFor();
  await page.getByRole('button', { name: 'Turn on Maintenance mode' }).click();
  await page.getByLabel(/Reason/).fill('admin smoke test');
  await page.getByRole('button', { name: 'Confirm' }).click();
  await page.getByRole('button', { name: 'Turn off Maintenance mode' }).waitFor();
  check('feature flag changed through admin-action', true);
  await page.getByRole('button', { name: 'Turn off Maintenance mode' }).click();
  await page.getByLabel(/Reason/).fill('admin smoke test revert');
  await page.getByRole('button', { name: 'Confirm' }).click();
  await page.getByRole('button', { name: 'Turn on Maintenance mode' }).waitFor();
  check('feature flag restored', true);

  await page.getByRole('link', { name: 'Audit Logs' }).click();
  await page.getByRole('cell', { name: 'feature_flag.changed' }).first().waitFor();
  check('flag changes visible in audit log', (await page.getByRole('cell', { name: 'feature_flag.changed' }).count()) >= 2);

  await page.getByRole('button', { name: 'Sign out' }).click();
  await page.getByRole('heading', { name: 'someone. admin' }).waitFor();
  const stored = await page.evaluate(() => JSON.stringify({ ...sessionStorage }) + JSON.stringify({ ...localStorage }));
  check('sign out clears stored tokens', !/access_token|refresh_token/.test(stored));
  // The only expected failure is the deliberate wrong-password attempt (GoTrue 400), which the
  // browser itself logs as a resource error. Anything else fails the run.
  const unexpectedHttp = httpFailures.filter((f) => f !== '400 POST /auth/v1/token');
  const unexpectedConsole = consoleErrors.filter((t) => !/status of 400/.test(t));
  check('only the expected wrong-password request failed', httpFailures.length === 1 && unexpectedHttp.length === 0);
  check('no unexpected console errors', unexpectedConsole.length === 0 && consoleErrors.length <= 1);
  for (const line of [...unexpectedHttp, ...unexpectedConsole]) console.log('  unexpected:', line);
} catch (e) {
  failures.push(String(e));
  console.log('FAIL ', e);
  await page.screenshot({ path: process.env.SMOKE_SCREENSHOT ?? '/tmp/admin-smoke-failure.png' });
} finally {
  await browser.close();
}
console.log(failures.length ? `\n${failures.length} failure(s)` : '\nall admin smoke checks passed');
process.exit(failures.length ? 1 : 0);
