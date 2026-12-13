// Application errors and the mapping from database error codes to safe API errors.
// Raw database errors, SQL text and stack traces never reach a client (PRD §20.1).

export class AppError extends Error {
  constructor(
    readonly code: string,
    readonly status: number,
    readonly publicMessage: string,
    readonly retryable = false,
    readonly details?: Record<string, unknown>,
  ) {
    super(code);
    this.name = 'AppError';
  }
}

type Spec = [status: number, message: string, retryable?: boolean];

// Codes raised with `raise exception '<CODE>'` in SQL, plus codes used by the functions.
export const ERROR_CATALOGUE: Record<string, Spec> = {
  // Generic
  BAD_REQUEST: [400, 'The request could not be understood.'],
  VALIDATION_FAILED: [422, 'Some details need attention.'],
  PAYLOAD_TOO_LARGE: [413, 'The request is too large.'],
  METHOD_NOT_ALLOWED: [405, 'This method is not allowed.'],
  NOT_FOUND: [404, 'We could not find that.'],
  RATE_LIMITED: [429, 'Too many attempts. Please wait and try again.', true],
  IDEMPOTENCY_KEY_REQUIRED: [400, 'This request needs an idempotency key.'],
  IDEMPOTENCY_KEY_REUSED: [409, 'This idempotency key was already used for a different request.'],
  REQUEST_IN_PROGRESS: [409, 'This request is already being processed.', true],
  INTERNAL: [500, 'Something went wrong on our side. Please try again.', true],
  SERVICE_UNAVAILABLE: [503, 'The service is temporarily unavailable.', true],
  CONFIGURATION_INVALID: [500, 'The service is not configured correctly.'],
  // Auth and accounts
  UNAUTHENTICATED: [401, 'Please sign in again.'],
  FORBIDDEN: [403, 'You do not have permission to do that.'],
  MFA_REQUIRED: [403, 'Verify with your authenticator app to continue.'],
  ACCOUNT_RESTRICTED: [403, 'Your account is restricted. Contact support for help.'],
  PROFILE_NOT_FOUND: [404, 'We could not find your profile.'],
  REGISTRATION_CLOSED: [403, 'New registrations are paused right now. Please try again later.', true],
  UNDERAGE: [422, 'someone. is only for adults aged 18 and over.'],
  INVALID_DATE_OF_BIRTH: [422, 'Enter a valid date of birth.'],
  POLICY_ACCEPTANCE_REQUIRED: [422, 'Please accept the current Terms and Privacy Policy.'],
  POLICIES_UNAVAILABLE: [503, 'Registration is temporarily unavailable.', true],
  WEAK_PASSWORD: [422, 'Choose a stronger password.'],
  INVALID_REGISTRATION: [422, 'Some details need attention.'],
  REGISTRATION_FAILED: [502, 'We could not complete registration. Please try again.', true],
  NO_CANCELLABLE_REQUEST: [409, 'There is no deletion request to cancel.'],
  // Admin
  REASON_REQUIRED: [422, 'A reason is required.'],
  SELF_GRANT_FORBIDDEN: [403, 'You cannot change your own roles.'],
  SELF_ACTION_FORBIDDEN: [403, 'You cannot do this to your own account.'],
  ROLE_ALREADY_ACTIVE: [409, 'This person already has that role.'],
  ROLE_NOT_ACTIVE: [409, 'This person does not have that role.'],
  LAST_SUPER_ADMIN: [409, 'At least one super admin must remain.'],
  TARGET_NOT_ACTIVE: [409, 'That account is not active.'],
  INVALID_STATUS: [422, 'That status change is not allowed.'],
  UNKNOWN_EVENT: [422, 'Unknown event.'],
};

export function appError(code: string, details?: Record<string, unknown>): AppError {
  const spec = ERROR_CATALOGUE[code] ?? ERROR_CATALOGUE.INTERNAL;
  const known = code in ERROR_CATALOGUE;
  return new AppError(known ? code : 'INTERNAL', spec[0], spec[1], spec[2] ?? false, details);
}

/**
 * Maps an error returned by PostgREST / supabase-js to an AppError. Only the exception
 * message of a P0001 raise (our own catalogue codes) is trusted; anything else becomes INTERNAL
 * (or FORBIDDEN for a privilege error) without exposing the original text.
 */
export function fromDbError(err: { code?: string; message?: string } | null | undefined): AppError {
  if (!err) return appError('INTERNAL');
  if (
    err.code === 'P0001' && err.message && /^[A-Z_]{3,64}$/.test(err.message) &&
    err.message in ERROR_CATALOGUE
  ) {
    return appError(err.message);
  }
  if (err.code === '42501') return appError('FORBIDDEN');
  if (err.code === 'PGRST301' || err.code === 'PGRST302') return appError('UNAUTHENTICATED');
  return appError('INTERNAL');
}
