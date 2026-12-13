// Request handling: request IDs, CORS, body limits, schema validation, the standard response
// envelope (PRD §20.1), rate limiting and idempotency (PRD §20.2).
import { z } from 'zod';
import { AppError, appError, fromDbError } from './errors.ts';
import { createLogger, type Logger } from './log.ts';

export const MAX_BODY_BYTES = 16 * 1024;

/** Minimal RPC surface shared by supabase-js clients and test fakes. */
export interface Rpc {
  rpc(fn: string, args?: Record<string, unknown>): PromiseLike<{
    data: unknown;
    error: { code?: string; message?: string } | null;
  }>;
}

export interface Ctx {
  req: Request;
  requestId: string;
  log: Logger;
  ip: string;
}

export type Result = { status?: number; data: unknown; headers?: Record<string, string> };

export interface HandlerOptions {
  name: string;
  methods: string[];
  allowedOrigins: string[];
  logSink?: (line: string) => void;
}

export function envelopeOk(data: unknown, requestId: string) {
  return { success: true as const, data, requestId };
}

export function envelopeError(err: AppError, requestId: string) {
  return {
    success: false as const,
    error: {
      code: err.code,
      message: err.publicMessage,
      retryable: err.retryable,
      ...(err.details ? { details: err.details } : {}),
    },
    requestId,
  };
}

function corsHeaders(req: Request, allowed: string[]): Record<string, string> {
  const origin = req.headers.get('origin');
  const h: Record<string, string> = {
    'access-control-allow-headers': 'authorization, x-client-info, apikey, content-type, idempotency-key',
    'access-control-allow-methods': 'POST, GET, OPTIONS',
    'access-control-max-age': '600',
    vary: 'Origin',
  };
  if (origin && (allowed.includes(origin) || allowed.includes('*'))) {
    h['access-control-allow-origin'] = origin;
  }
  return h;
}

export function clientIp(req: Request): string {
  const fwd = req.headers.get('x-forwarded-for');
  return (fwd?.split(',')[0] ?? req.headers.get('x-real-ip') ?? 'unknown').trim();
}

export function json(status: number, body: unknown, headers: Record<string, string> = {}): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      'content-type': 'application/json; charset=utf-8',
      'cache-control': 'no-store',
      'x-content-type-options': 'nosniff',
      ...headers,
    },
  });
}

export function handler(opts: HandlerOptions, fn: (ctx: Ctx) => Promise<Result>) {
  return async (req: Request): Promise<Response> => {
    const requestId = crypto.randomUUID();
    const log = createLogger({ fn: opts.name, requestId }, opts.logSink);
    const cors = corsHeaders(req, opts.allowedOrigins);
    if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: cors });
    const started = performance.now();
    try {
      if (!opts.methods.includes(req.method)) throw appError('METHOD_NOT_ALLOWED');
      const out = await fn({ req, requestId, log, ip: clientIp(req) });
      log.info('ok', { status: out.status ?? 200, ms: Math.round(performance.now() - started) });
      return json(out.status ?? 200, envelopeOk(out.data, requestId), {
        ...cors,
        'x-request-id': requestId,
        ...out.headers,
      });
    } catch (e) {
      const err = e instanceof AppError ? e : appError('INTERNAL');
      if (!(e instanceof AppError)) {
        // Log the type only: messages of unexpected errors may contain data.
        log.error('unhandled', { errorType: (e as Error)?.name ?? typeof e });
      } else {
        log.warn('rejected', { code: err.code, status: err.status });
      }
      const headers: Record<string, string> = { ...cors, 'x-request-id': requestId };
      const retryAfter = err.details?.retryAfterSeconds;
      if (typeof retryAfter === 'number') headers['retry-after'] = String(retryAfter);
      return json(err.status, envelopeError(err, requestId), headers);
    }
  };
}

/** Reads and validates a JSON body. Validation errors expose field paths and codes, never values. */
export async function readJson<T extends z.ZodType>(req: Request, schema: T): Promise<z.infer<T>> {
  const len = Number(req.headers.get('content-length') ?? '0');
  if (len > MAX_BODY_BYTES) throw appError('PAYLOAD_TOO_LARGE');
  const text = await req.text();
  if (new TextEncoder().encode(text).length > MAX_BODY_BYTES) throw appError('PAYLOAD_TOO_LARGE');
  let body: unknown;
  try {
    body = text ? JSON.parse(text) : {};
  } catch {
    throw appError('BAD_REQUEST');
  }
  const parsed = schema.safeParse(body);
  if (!parsed.success) {
    throw appError('VALIDATION_FAILED', {
      fields: parsed.error.issues.map((i) => ({ path: i.path.join('.'), code: i.code })),
    });
  }
  return parsed.data;
}

export async function callRpc<T = unknown>(db: Rpc, fn: string, args?: Record<string, unknown>): Promise<T> {
  const { data, error } = await db.rpc(fn, args);
  if (error) throw fromDbError(error);
  return data as T;
}

export async function rateLimit(db: Rpc, bucket: string, subject: string, limit: number, windowS: number) {
  const r = await callRpc<{ allowed: boolean; retry_after_s: number }>(db, 'rate_limit_hit', {
    p_bucket: bucket,
    p_subject: subject,
    p_limit: limit,
    p_window_s: windowS,
  });
  if (!r.allowed) throw appError('RATE_LIMITED', { retryAfterSeconds: r.retry_after_s });
}

export async function sha256Hex(s: string): Promise<string> {
  const d = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(s));
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

const IDEMPOTENCY_KEY = /^[A-Za-z0-9_-]{16,128}$/;

/**
 * Runs `fn` at most once per (scope, subject, key). A completed result is replayed; a different
 * body with the same key is refused; a retryable failure releases the key.
 */
export async function withIdempotency(
  db: Rpc,
  req: Request,
  scope: string,
  subject: string,
  body: unknown,
  fn: () => Promise<Result>,
): Promise<Result> {
  const key = req.headers.get('idempotency-key');
  if (!key || !IDEMPOTENCY_KEY.test(key)) throw appError('IDEMPOTENCY_KEY_REQUIRED');
  const hash = await sha256Hex(JSON.stringify(body));
  const begin = await callRpc<{ state: string; response?: unknown; http_status?: number }>(
    db,
    'idempotency_begin',
    {
      p_scope: scope,
      p_subject: subject,
      p_key: key,
      p_request_hash: hash,
    },
  );
  if (begin.state === 'REPLAY') {
    return {
      status: begin.http_status ?? 200,
      data: begin.response,
      headers: { 'idempotent-replay': 'true' },
    };
  }
  if (begin.state === 'MISMATCH') throw appError('IDEMPOTENCY_KEY_REUSED');
  if (begin.state === 'IN_PROGRESS') throw appError('REQUEST_IN_PROGRESS');
  try {
    const out = await fn();
    await callRpc(db, 'idempotency_complete', {
      p_scope: scope,
      p_subject: subject,
      p_key: key,
      p_response: out.data,
      p_http_status: out.status ?? 200,
    });
    return out;
  } catch (e) {
    if (!(e instanceof AppError) || e.retryable) {
      await db.rpc('idempotency_abandon', { p_scope: scope, p_subject: subject, p_key: key });
    } else {
      // A definitive refusal is stored so a retry gets the same answer.
      await callRpc(db, 'idempotency_complete', {
        p_scope: scope,
        p_subject: subject,
        p_key: key,
        p_response: { error: e.code },
        p_http_status: e.status,
      }).catch(() => undefined);
    }
    throw e;
  }
}
