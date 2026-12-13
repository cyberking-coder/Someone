// admin-action: permission-controlled administrative operations (PRD §20, §21).
// The function validates input and forwards the call as the administrator; the database checks
// the admin role and MFA (aal2) and writes the audit record in the same transaction.
import { z } from 'zod';
import { type AuthVerifier, requireCaller } from '../_shared/auth.ts';
import { appError } from '../_shared/errors.ts';
import { callRpc, handler, rateLimit, readJson, type Rpc } from '../_shared/http.ts';

const Role = z.enum([
  'CUSTOMER',
  'LISTENER',
  'SUPER_ADMIN',
  'OPERATIONS',
  'QUALITY',
  'SAFETY',
  'FINANCE',
  'SUPPORT',
]);
const Reason = z.string().trim().min(3).max(500);

export const AdminActionBody = z.discriminatedUnion('action', [
  z.object({ action: z.literal('grant_role'), user_id: z.string().uuid(), role: Role, reason: Reason })
    .strict(),
  z.object({ action: z.literal('revoke_role'), user_id: z.string().uuid(), role: Role, reason: Reason })
    .strict(),
  z.object({
    action: z.literal('set_account_status'),
    user_id: z.string().uuid(),
    status: z.enum(['ACTIVE', 'SUSPENDED']),
    reason: Reason,
  }).strict(),
  z.object({
    action: z.literal('set_feature_flag'),
    key: z.enum([
      'registration',
      'free_trials',
      'instant_matching',
      'scheduled_bookings',
      'paid_checkout',
      'new_audio_sessions',
      'new_recordings',
      'settlements',
      'maintenance_mode',
    ]),
    enabled: z.boolean(),
    reason: Reason,
  }).strict(),
]);

export interface AdminDeps {
  allowedOrigins: string[];
  verifier: AuthVerifier;
  serviceDb: Rpc;
  userDb: (token: string) => Rpc;
  logSink?: (line: string) => void;
}

export function createAdminHandler(deps: AdminDeps) {
  return handler(
    { name: 'admin-action', methods: ['POST'], allowedOrigins: deps.allowedOrigins, logSink: deps.logSink },
    async ({ req, requestId, log }) => {
      const caller = await requireCaller(req, deps.verifier);
      // Fail fast; the database enforces the same rule authoritatively.
      if (caller.aal !== 'aal2') throw appError('MFA_REQUIRED');
      await rateLimit(deps.serviceDb, 'admin-action', caller.userId, 60, 60);
      const b = await readJson(req, AdminActionBody);
      const db = deps.userDb(caller.token);
      let data: unknown;
      switch (b.action) {
        case 'grant_role':
          data = {
            assignment_id: await callRpc(db, 'admin_grant_role', {
              p_user: b.user_id,
              p_role: b.role,
              p_reason: b.reason,
              p_request_id: requestId,
            }),
          };
          break;
        case 'revoke_role':
          await callRpc(db, 'admin_revoke_role', {
            p_user: b.user_id,
            p_role: b.role,
            p_reason: b.reason,
            p_request_id: requestId,
          });
          data = { revoked: true };
          break;
        case 'set_account_status':
          await callRpc(db, 'admin_set_account_status', {
            p_user: b.user_id,
            p_status: b.status,
            p_reason: b.reason,
            p_request_id: requestId,
          });
          data = { status: b.status };
          break;
        case 'set_feature_flag':
          await callRpc(db, 'admin_set_feature_flag', {
            p_key: b.key,
            p_enabled: b.enabled,
            p_reason: b.reason,
            p_request_id: requestId,
          });
          data = { key: b.key, enabled: b.enabled };
          break;
      }
      log.info('admin action', { action: b.action });
      return { data };
    },
  );
}
