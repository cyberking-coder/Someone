// request-account-deletion: record (or cancel) the caller's deletion request (PRD §8.4).
// The deletion workflow itself (data export window, anonymisation, evidence holds) is Phase 6.
import { z } from 'zod';
import { type AuthVerifier, requireCaller } from '../_shared/auth.ts';
import { callRpc, handler, rateLimit, readJson, type Rpc } from '../_shared/http.ts';

const Body = z.object({ action: z.enum(['request', 'cancel']).default('request') }).strict();

export interface DeletionDeps {
  allowedOrigins: string[];
  verifier: AuthVerifier;
  serviceDb: Rpc;
  userDb: (token: string) => Rpc;
  logSink?: (line: string) => void;
}

export function createDeletionHandler(deps: DeletionDeps) {
  return handler(
    {
      name: 'request-account-deletion',
      methods: ['POST'],
      allowedOrigins: deps.allowedOrigins,
      logSink: deps.logSink,
    },
    async ({ req, requestId }) => {
      const caller = await requireCaller(req, deps.verifier);
      await rateLimit(deps.serviceDb, 'account-deletion', caller.userId, 10, 60 * 60);
      const body = await readJson(req, Body);
      const fn = body.action === 'cancel' ? 'cancel_account_deletion' : 'request_account_deletion';
      const data = await callRpc(deps.userDb(caller.token), fn, { p_request_id: requestId });
      return { data };
    },
  );
}
