import type { SupabaseClient } from '@supabase/supabase-js';
import type { AdminConfig } from '@/lib/config';
import type { AccountRow, AdminAction, AuditEntry, FeatureFlag, MfaEnrollment, MfaStatus, MyAccount } from '@/types/domain';
import { ApiError, fromPostgrest, GENERIC_ERROR, parseEnvelope } from './envelope';

/** Everything the admin UI may do. Components depend on this interface, never on Supabase. */
export interface AdminServices {
  hasSession(): Promise<boolean>;
  onAuthChange(cb: () => void): () => void;
  signIn(email: string, password: string): Promise<void>;
  signOut(): Promise<void>;
  mfaStatus(): Promise<MfaStatus>;
  mfaEnroll(): Promise<MfaEnrollment>;
  mfaVerify(factorId: string, code: string): Promise<void>;
  myAccount(): Promise<MyAccount>;
  listAccounts(search: string): Promise<AccountRow[]>;
  listFlags(): Promise<FeatureFlag[]>;
  listAudit(): Promise<AuditEntry[]>;
  adminAction(body: AdminAction): Promise<unknown>;
}

export function createAdminServices(client: SupabaseClient, config: AdminConfig): AdminServices {
  const rpc = async <T>(fn: string, args?: Record<string, unknown>): Promise<T> => {
    const { data, error } = await client.rpc(fn, args);
    if (error) throw fromPostgrest(error);
    return data as T;
  };

  return {
    async hasSession() {
      const { data } = await client.auth.getSession();
      return data.session !== null;
    },
    onAuthChange(cb) {
      const { data } = client.auth.onAuthStateChange(() => {
        // Deferred: calling auth methods inside this callback can deadlock supabase-js.
        setTimeout(cb, 0);
      });
      return () => data.subscription.unsubscribe();
    },
    async signIn(email, password) {
      const { error } = await client.auth.signInWithPassword({ email: email.trim(), password });
      if (error) {
        // Same message for unknown email and wrong password (no enumeration).
        if (error.code === 'email_not_confirmed') {
          throw new ApiError('EMAIL_NOT_VERIFIED', 'Verify your email address before signing in.', false);
        }
        if (error.status === 429) throw new ApiError('RATE_LIMITED', 'Too many attempts. Please wait and try again.', true);
        throw new ApiError('INVALID_CREDENTIALS', 'Email or password is incorrect.', false);
      }
    },
    async signOut() {
      const { error } = await client.auth.signOut({ scope: 'global' });
      if (error) await client.auth.signOut({ scope: 'local' });
    },
    async mfaStatus() {
      const [aal, factors] = await Promise.all([
        client.auth.mfa.getAuthenticatorAssuranceLevel(),
        client.auth.mfa.listFactors(),
      ]);
      if (aal.error || factors.error) throw GENERIC_ERROR;
      const verified = factors.data.totp.find((f) => f.status === 'verified');
      return { currentLevel: aal.data.currentLevel as MfaStatus['currentLevel'], verifiedFactorId: verified?.id ?? null };
    },
    async mfaEnroll() {
      // Remove abandoned, unverified factors first so enrolment can be retried.
      const existing = await client.auth.mfa.listFactors();
      for (const f of existing.data?.all ?? []) {
        if (f.status !== 'verified') await client.auth.mfa.unenroll({ factorId: f.id });
      }
      const { data, error } = await client.auth.mfa.enroll({ factorType: 'totp', friendlyName: `admin-${Date.now()}` });
      if (error || !data) throw GENERIC_ERROR;
      return { factorId: data.id, qrCode: data.totp.qr_code, secret: data.totp.secret };
    },
    async mfaVerify(factorId, code) {
      const { error } = await client.auth.mfa.challengeAndVerify({ factorId, code });
      if (error) throw new ApiError('MFA_INVALID', 'That code did not work. Check your authenticator and try again.', true);
    },
    myAccount: () => rpc<MyAccount>('get_my_account'),
    listAccounts: (search) => rpc<AccountRow[]>('admin_list_accounts', { p_search: search || null, p_limit: 50 }),
    async listFlags() {
      const { data, error } = await client.from('feature_flags').select('key, enabled, updated_at').order('key');
      if (error) throw fromPostgrest(error);
      return data as FeatureFlag[];
    },
    async listAudit() {
      const { data, error } = await client
        .from('audit_logs')
        .select('id, actor_id, action, resource_type, resource_id, request_id, details, created_at')
        .order('created_at', { ascending: false })
        .limit(100);
      if (error) throw fromPostgrest(error);
      return data as AuditEntry[];
    },
    async adminAction(body) {
      const { data } = await client.auth.getSession();
      const token = data.session?.access_token;
      if (!token) throw new ApiError('UNAUTHENTICATED', 'Please sign in again.', false);
      let res: Response;
      try {
        res = await fetch(`${config.supabaseUrl}/functions/v1/admin-action`, {
          method: 'POST',
          headers: { apikey: config.anonKey, authorization: `Bearer ${token}`, 'content-type': 'application/json' },
          body: JSON.stringify(body),
        });
      } catch {
        throw new ApiError('OFFLINE', 'You appear to be offline. Check your connection and try again.', true);
      }
      return parseEnvelope(await res.json().catch(() => null));
    },
  };
}
