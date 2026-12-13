// Caller authentication for Edge Functions. Access tokens are verified by Supabase Auth
// (getUser), never trusted from the client. Roles are not read from the token: the database
// derives them from role_assignments.
import { appError } from './errors.ts';

export interface Caller {
  userId: string;
  aal: 'aal1' | 'aal2';
  token: string;
}

export interface AuthVerifier {
  getUser(token: string): Promise<{ data: { user: { id: string } | null }; error: unknown }>;
}

export function bearer(req: Request): string {
  const h = req.headers.get('authorization') ?? '';
  const m = /^Bearer ([A-Za-z0-9._-]+)$/.exec(h);
  if (!m) throw appError('UNAUTHENTICATED');
  return m[1];
}

function decodePayload(token: string): Record<string, unknown> {
  const part = token.split('.')[1];
  if (!part) throw appError('UNAUTHENTICATED');
  try {
    const b64 = part.replace(/-/g, '+').replace(/_/g, '/').padEnd(Math.ceil(part.length / 4) * 4, '=');
    return JSON.parse(atob(b64));
  } catch {
    throw appError('UNAUTHENTICATED');
  }
}

export async function requireCaller(req: Request, verifier: AuthVerifier): Promise<Caller> {
  const token = bearer(req);
  const { data, error } = await verifier.getUser(token);
  if (error || !data.user) throw appError('UNAUTHENTICATED');
  // The token was just verified by the Auth server, so its claims can be read.
  const claims = decodePayload(token);
  if (claims.sub !== data.user.id) throw appError('UNAUTHENTICATED');
  return { userId: data.user.id, aal: claims.aal === 'aal2' ? 'aal2' : 'aal1', token };
}
