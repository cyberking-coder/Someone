/**
 * Worker ⇄ backend request signing (PRD §14.9 "authenticated backend endpoint",
 * §23 replay protection).
 *
 * signature = hex(HMAC-SHA256(secret, `${timestamp}.${nonce}.${body}`))
 * Headers: x-someone-timestamp (unix s), x-someone-nonce (uuid), x-someone-signature.
 * The backend rejects |now - timestamp| > 300 s and any nonce seen within that window.
 */
const enc = new TextEncoder();

async function hmacHex(secret: string, msg: string): Promise<string> {
  const key = await crypto.subtle.importKey('raw', enc.encode(secret), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  const sig = new Uint8Array(await crypto.subtle.sign('HMAC', key, enc.encode(msg)));
  return [...sig].map((b) => b.toString(16).padStart(2, '0')).join('');
}

export const MAX_SKEW_SECONDS = 300;

export async function signRequest(secret: string, body: string, nowSec = Math.floor(Date.now() / 1000), nonce = crypto.randomUUID()) {
  if (!secret || secret.length < 32) throw new Error('WORKER_BACKEND_SECRET missing or too short');
  return {
    'x-someone-timestamp': String(nowSec),
    'x-someone-nonce': nonce,
    'x-someone-signature': await hmacHex(secret, `${nowSec}.${nonce}.${body}`),
  };
}

function timingSafeEqualHex(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

/** Backend-side verification (reference implementation for the Edge Function). */
export async function verifyRequest(
  secret: string,
  body: string,
  headers: Record<string, string | null | undefined>,
  seenNonce: (nonce: string) => boolean,
  nowSec = Math.floor(Date.now() / 1000),
): Promise<{ ok: true } | { ok: false; reason: string }> {
  const ts = Number(headers['x-someone-timestamp']);
  const nonce = headers['x-someone-nonce'];
  const sig = headers['x-someone-signature'];
  if (!Number.isFinite(ts) || !nonce || !sig) return { ok: false, reason: 'MISSING_HEADERS' };
  if (Math.abs(nowSec - ts) > MAX_SKEW_SECONDS) return { ok: false, reason: 'STALE' };
  const expected = await hmacHex(secret, `${ts}.${nonce}.${body}`);
  if (!timingSafeEqualHex(expected, sig)) return { ok: false, reason: 'BAD_SIGNATURE' };
  if (seenNonce(nonce)) return { ok: false, reason: 'REPLAY' };
  return { ok: true };
}
