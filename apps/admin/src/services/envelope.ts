// Standard API envelope (PRD §20.1). Only the server's safe message is ever shown.
export class ApiError extends Error {
  constructor(
    readonly code: string,
    readonly userMessage: string,
    readonly retryable: boolean,
    readonly requestId?: string,
  ) {
    super(code);
    this.name = 'ApiError';
  }
}

export const GENERIC_ERROR = new ApiError('INTERNAL', 'Something went wrong. Please try again.', true);

export function parseEnvelope<T>(body: unknown): T {
  if (!body || typeof body !== 'object') throw GENERIC_ERROR;
  const b = body as Record<string, unknown>;
  const requestId = typeof b.requestId === 'string' ? b.requestId : undefined;
  if (b.success === true) return b.data as T;
  const e = b.error as Record<string, unknown> | undefined;
  if (!e || typeof e.code !== 'string') throw GENERIC_ERROR;
  throw new ApiError(
    e.code,
    typeof e.message === 'string' ? e.message : GENERIC_ERROR.userMessage,
    e.retryable === true,
    requestId,
  );
}

const DB_MESSAGES: Record<string, string> = {
  FORBIDDEN: 'You do not have permission to do that.',
  MFA_REQUIRED: 'Verify with your authenticator app to continue.',
  ACCOUNT_RESTRICTED: 'Your account is restricted.',
  UNAUTHENTICATED: 'Please sign in again.',
};

/** Maps a PostgREST error; raw SQL messages are never shown. */
export function fromPostgrest(err: { code?: string; message?: string }): ApiError {
  const known = err.code === 'P0001' && err.message ? DB_MESSAGES[err.message] : undefined;
  if (known && err.message) return new ApiError(err.message, known, false);
  if (err.code === '42501') return new ApiError('FORBIDDEN', 'You do not have permission to do that.', false);
  return GENERIC_ERROR;
}

export function userMessage(e: unknown): string {
  return e instanceof ApiError ? e.userMessage : GENERIC_ERROR.userMessage;
}
