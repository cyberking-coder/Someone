/**
 * Worker ⇄ backend request signing, v2 (Founder Decision D-007, approved 2026-12-13).
 *
 * Headers
 *   x-someone-key-id     key identifier, "<env>-<label>", e.g. "dev-2026-12" (rotation)
 *   x-someone-timestamp  unix seconds, decimal integer
 *   x-someone-nonce      UUID v4, lower case
 *   x-someone-signature  lower-case hex HMAC-SHA256 (64 chars)
 *
 * String to sign (fields joined by "\n", no trailing newline):
 *   SOMEONE-HMAC-SHA256-V2
 *   <METHOD upper case>
 *   <canonical path>
 *   <canonical query>
 *   <timestamp>
 *   <nonce>
 *   <key id>
 *   <lower-case hex SHA-256 of the exact body bytes (empty body -> hash of "")>
 *
 * Canonical path: URL pathname split on "/", each segment percent-decoded then
 * re-encoded with RFC 3986 rules (unreserved A-Z a-z 0-9 - . _ ~ kept, everything
 * else %XX upper case). Empty, "." and ".." segments are rejected (no ambiguity).
 * Canonical query: every name=value pair decoded ("+" is NOT a space) and re-encoded the
 * same way, sorted by name then value (code-unit order), joined with "&"; "" if none.
 *
 * Verification order: header syntax -> clock skew (±300 s, server clock) -> key lookup
 * (key must belong to this environment) -> signature (crypto.subtle.verify, constant
 * time) -> atomic nonce consumption (durable store, retained ≥ 900 s).
 * Nonces are consumed only after the signature verifies, so unauthenticated traffic
 * cannot fill the nonce store.
 */
const enc = new TextEncoder();

export const SCHEME = 'SOMEONE-HMAC-SHA256-V2';
export const MAX_SKEW_SECONDS = 300;
/** ≥ 2 × skew so a nonce is remembered for its whole validity window (D-007: ≥ 10 min). */
export const NONCE_RETENTION_SECONDS = 900;
const MIN_SECRET_BYTES = 32;

const KEY_ID_RE = /^(dev|test|prod)-[a-z0-9][a-z0-9-]{0,30}$/;
const NONCE_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;
const TS_RE = /^[0-9]{1,12}$/;
const SIG_RE = /^[0-9a-f]{64}$/;

export type Environment = 'dev' | 'test' | 'prod';
/** keyId -> secret. Several entries may be active during rotation. */
export type Keyring = Record<string, string>;

function rfc3986(s: string): string {
  return encodeURIComponent(s).replace(/[!'()*]/g, (c) => '%' + c.charCodeAt(0).toString(16).toUpperCase());
}

function strictDecode(s: string): string {
  // decodeURIComponent throws on malformed escapes; we let that propagate as a rejection.
  return decodeURIComponent(s);
}

export function canonicalPath(pathname: string): string {
  if (!pathname.startsWith('/')) throw new Error('PATH_NOT_ABSOLUTE');
  const segs = pathname.slice(1).split('/');
  return '/' + segs.map((seg) => {
    const d = strictDecode(seg);
    if (d === '' || d === '.' || d === '..' || d.includes('/')) throw new Error('PATH_AMBIGUOUS');
    return rfc3986(d);
  }).join('/');
}

export function canonicalQuery(search: string): string {
  const q = search.startsWith('?') ? search.slice(1) : search;
  if (q === '') return '';
  const pairs = q.split('&').map((part) => {
    const i = part.indexOf('=');
    const k = i < 0 ? part : part.slice(0, i);
    const v = i < 0 ? '' : part.slice(i + 1);
    return [rfc3986(strictDecode(k)), rfc3986(strictDecode(v))] as const;
  });
  pairs.sort((a, b) => (a[0] < b[0] ? -1 : a[0] > b[0] ? 1 : a[1] < b[1] ? -1 : a[1] > b[1] ? 1 : 0));
  return pairs.map(([k, v]) => `${k}=${v}`).join('&');
}

async function sha256Hex(data: Uint8Array): Promise<string> {
  const h = new Uint8Array(await crypto.subtle.digest('SHA-256', data));
  return [...h].map((b) => b.toString(16).padStart(2, '0')).join('');
}

export async function stringToSign(p: {
  method: string; url: string; timestamp: string; nonce: string; keyId: string; body: Uint8Array;
}): Promise<string> {
  const u = new URL(p.url);
  return [SCHEME, p.method.toUpperCase(), canonicalPath(u.pathname), canonicalQuery(u.search),
    p.timestamp, p.nonce, p.keyId, await sha256Hex(p.body)].join('\n');
}

async function hmacKey(secret: string, usage: 'sign' | 'verify') {
  if (!secret || enc.encode(secret).length < MIN_SECRET_BYTES) throw new Error('SECRET_MISSING_OR_SHORT');
  return crypto.subtle.importKey('raw', enc.encode(secret), { name: 'HMAC', hash: 'SHA-256' }, false, [usage]);
}

export async function signRequest(opts: {
  keyId: string; secret: string; method: string; url: string; body?: string | Uint8Array;
  nowSec?: number; nonce?: string;
}): Promise<Record<string, string>> {
  if (!KEY_ID_RE.test(opts.keyId)) throw new Error('BAD_KEY_ID');
  const body = typeof opts.body === 'string' ? enc.encode(opts.body) : (opts.body ?? new Uint8Array());
  const timestamp = String(opts.nowSec ?? Math.floor(Date.now() / 1000));
  const nonce = opts.nonce ?? crypto.randomUUID();
  const sts = await stringToSign({ method: opts.method, url: opts.url, timestamp, nonce, keyId: opts.keyId, body });
  const sig = new Uint8Array(await crypto.subtle.sign('HMAC', await hmacKey(opts.secret, 'sign'), enc.encode(sts)));
  return {
    'x-someone-key-id': opts.keyId,
    'x-someone-timestamp': timestamp,
    'x-someone-nonce': nonce,
    'x-someone-signature': [...sig].map((b) => b.toString(16).padStart(2, '0')).join(''),
  };
}

export type VerifyFailure =
  | 'MISSING_HEADERS' | 'MALFORMED_HEADERS' | 'STALE' | 'UNKNOWN_KEY' | 'WRONG_ENVIRONMENT'
  | 'BAD_REQUEST_TARGET' | 'BAD_SIGNATURE' | 'REPLAY';

/**
 * Backend-side verification (reference implementation for the Edge Function).
 * consumeNonce must be ATOMIC and DURABLE: return true only for the first caller that
 * stores (keyId, nonce); see poc/sql/004_request_nonces.sql.
 */
export async function verifyRequest(opts: {
  environment: Environment;
  keyring: Keyring;
  method: string;
  url: string;
  body: Uint8Array;
  headers: { get(name: string): string | null };
  consumeNonce: (keyId: string, nonce: string, retainSeconds: number) => Promise<boolean>;
  nowSec?: number;
}): Promise<{ ok: true; keyId: string } | { ok: false; reason: VerifyFailure }> {
  const keyId = opts.headers.get('x-someone-key-id');
  const ts = opts.headers.get('x-someone-timestamp');
  const nonce = opts.headers.get('x-someone-nonce');
  const sig = opts.headers.get('x-someone-signature');
  if (!keyId || !ts || !nonce || !sig) return { ok: false, reason: 'MISSING_HEADERS' };
  if (!KEY_ID_RE.test(keyId) || !TS_RE.test(ts) || !NONCE_RE.test(nonce) || !SIG_RE.test(sig)) {
    return { ok: false, reason: 'MALFORMED_HEADERS' };
  }
  const now = opts.nowSec ?? Math.floor(Date.now() / 1000);
  if (Math.abs(now - Number(ts)) > MAX_SKEW_SECONDS) return { ok: false, reason: 'STALE' };
  if (!keyId.startsWith(opts.environment + '-')) return { ok: false, reason: 'WRONG_ENVIRONMENT' };
  const secret = Object.prototype.hasOwnProperty.call(opts.keyring, keyId) ? opts.keyring[keyId] : undefined;
  if (!secret) return { ok: false, reason: 'UNKNOWN_KEY' };

  let sts: string;
  try {
    sts = await stringToSign({ method: opts.method, url: opts.url, timestamp: ts, nonce, keyId, body: opts.body });
  } catch {
    return { ok: false, reason: 'BAD_REQUEST_TARGET' };
  }
  const sigBytes = new Uint8Array(32);
  for (let i = 0; i < 32; i++) sigBytes[i] = parseInt(sig.slice(i * 2, i * 2 + 2), 16);
  const valid = await crypto.subtle.verify('HMAC', await hmacKey(secret, 'verify'), sigBytes, enc.encode(sts));
  if (!valid) return { ok: false, reason: 'BAD_SIGNATURE' };

  if (!(await opts.consumeNonce(keyId, nonce, NONCE_RETENTION_SECONDS))) return { ok: false, reason: 'REPLAY' };
  return { ok: true, keyId };
}
