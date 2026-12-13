// Structured logging with redaction. Never log passwords, OTPs, tokens, payment credentials,
// conversation content, identity documents, recording URLs or R2 credentials (PRD §23).

const SENSITIVE_KEY =
  /pass(word)?|otp|token|secret|authori[sz]ation|cookie|api[-_]?key|signature|credential|email|phone|date_of_birth|dob|url|content|transcript|card|account_number|ifsc|r2_/i;

const MAX_DEPTH = 5;

export function redact(value: unknown, depth = 0): unknown {
  if (depth > MAX_DEPTH) return '[depth]';
  if (Array.isArray(value)) return value.map((v) => redact(v, depth + 1));
  if (value && typeof value === 'object') {
    const out: Record<string, unknown> = {};
    for (const [k, v] of Object.entries(value as Record<string, unknown>)) {
      out[k] = SENSITIVE_KEY.test(k) ? '[redacted]' : redact(v, depth + 1);
    }
    return out;
  }
  if (typeof value === 'string') {
    // Bearer tokens / JWTs that slipped into a free-text field.
    return value
      .replace(/eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}/g, '[jwt]')
      .replace(/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/g, '[email]');
  }
  return value;
}

export type LogFields = Record<string, unknown>;

export interface Logger {
  info(msg: string, fields?: LogFields): void;
  warn(msg: string, fields?: LogFields): void;
  error(msg: string, fields?: LogFields): void;
}

export function createLogger(base: LogFields, sink: (line: string) => void = console.log): Logger {
  const emit = (level: string, msg: string, fields?: LogFields) =>
    sink(
      JSON.stringify({
        level,
        msg,
        ts: new Date().toISOString(),
        ...(redact({ ...base, ...fields }) as LogFields),
      }),
    );
  return {
    info: (m, f) => emit('info', m, f),
    warn: (m, f) => emit('warn', m, f),
    error: (m, f) => emit('error', m, f),
  };
}
