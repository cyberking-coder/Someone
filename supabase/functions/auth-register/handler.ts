// auth-register: validated, rate-limited email registration (PRD §8.1, §8.3, §8.4).
// Validates on the server, then asks Supabase Auth to create the user and send the verification
// email. The database trigger re-validates age and policy acceptance, so a client that calls the
// Auth API directly gets no weaker rules. The response is the same whether or not the email is
// already registered, so the endpoint cannot be used to discover accounts.
import { z } from 'zod';
import { ageOn, isRealDate, todayInIndia } from '../_shared/age.ts';
import { appError } from '../_shared/errors.ts';
import { callRpc, handler, rateLimit, readJson, type Rpc } from '../_shared/http.ts';

export const RegisterBody = z.object({
  email: z.string().trim().toLowerCase().email().max(254),
  password: z.string().min(10).max(72)
    .regex(/[a-z]/, 'lowercase').regex(/[A-Z]/, 'uppercase').regex(/[0-9]/, 'digit'),
  display_name: z.string().trim().min(1).max(40).regex(/^[^\p{Cc}<>]+$/u),
  date_of_birth: z.string().refine(isRealDate, 'date'),
  preferred_language: z.enum(['en', 'hi', 'hinglish']),
  accepted_policy_version_ids: z.array(z.string().uuid()).min(1).max(10),
}).strict();

export type SignUpResult = { status: number; errorCode?: string };

export interface RegisterDeps {
  allowedOrigins: string[];
  serviceDb: Rpc;
  /** Calls Supabase Auth /signup. Never returns tokens to this handler's caller. */
  signUp(input: { email: string; password: string; data: Record<string, unknown> }): Promise<SignUpResult>;
  now?: () => Date;
  logSink?: (line: string) => void;
}

type Requirements = { registration_open: boolean; policies: { id: string }[] };

export function createRegisterHandler(deps: RegisterDeps) {
  return handler(
    { name: 'auth-register', methods: ['POST'], allowedOrigins: deps.allowedOrigins, logSink: deps.logSink },
    async ({ req, ip }) => {
      await rateLimit(deps.serviceDb, 'register:ip', ip, 10, 15 * 60);
      const body = await readJson(req, RegisterBody);
      await rateLimit(deps.serviceDb, 'register:email', body.email, 3, 60 * 60);

      const reqs = await callRpc<Requirements>(deps.serviceDb, 'get_registration_requirements');
      if (!reqs.registration_open) throw appError('REGISTRATION_CLOSED');
      if (reqs.policies.length < 2) throw appError('POLICIES_UNAVAILABLE');
      const accepted = new Set(body.accepted_policy_version_ids);
      if (!reqs.policies.every((p) => accepted.has(p.id))) throw appError('POLICY_ACCEPTANCE_REQUIRED');

      const today = todayInIndia(deps.now?.() ?? new Date());
      if (body.date_of_birth < '1900-01-01' || body.date_of_birth > today) {
        throw appError('INVALID_DATE_OF_BIRTH');
      }
      if (ageOn(body.date_of_birth, today) < 18) throw appError('UNDERAGE');

      const r = await deps.signUp({
        email: body.email,
        password: body.password,
        data: {
          display_name: body.display_name,
          date_of_birth: body.date_of_birth,
          preferred_language: body.preferred_language,
          accepted_policy_version_ids: reqs.policies.map((p) => p.id),
        },
      });
      if (r.status >= 200 && r.status < 300) {
        return { status: 202, data: { status: 'VERIFICATION_PENDING' } };
      }
      switch (r.errorCode) {
        case 'user_already_exists':
        case 'email_exists':
          // Same answer as success: no account enumeration.
          return { status: 202, data: { status: 'VERIFICATION_PENDING' } };
        case 'weak_password':
          throw appError('WEAK_PASSWORD');
        case 'email_address_invalid':
        case 'validation_failed':
          throw appError('VALIDATION_FAILED', { fields: [{ path: 'email', code: 'invalid' }] });
        case 'signup_disabled':
          throw appError('REGISTRATION_CLOSED');
        case 'over_email_send_rate_limit':
        case 'over_request_rate_limit':
          throw appError('RATE_LIMITED', { retryAfterSeconds: 60 });
        default:
          throw appError('REGISTRATION_FAILED');
      }
    },
  );
}

/** Real Supabase Auth call. */
export function gotrueSignUp(supabaseUrl: string, anonKey: string, redirectTo?: string) {
  return async (
    input: { email: string; password: string; data: Record<string, unknown> },
  ): Promise<SignUpResult> => {
    const url = new URL(`${supabaseUrl}/auth/v1/signup`);
    if (redirectTo) url.searchParams.set('redirect_to', redirectTo);
    const res = await fetch(url, {
      method: 'POST',
      headers: { apikey: anonKey, 'content-type': 'application/json' },
      body: JSON.stringify(input),
    });
    let errorCode: string | undefined;
    if (!res.ok) {
      try {
        const b = await res.json();
        errorCode = typeof b?.error_code === 'string' ? b.error_code : undefined;
      } catch { /* ignore */ }
    } else {
      await res.body?.cancel();
    }
    return { status: res.status, errorCode };
  };
}
