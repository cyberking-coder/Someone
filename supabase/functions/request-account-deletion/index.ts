import { loadConfig } from '../_shared/config.ts';
import { anonClient, serviceClient, userClient } from '../_shared/supabase.ts';
import { createDeletionHandler } from './handler.ts';

const config = loadConfig((k) => Deno.env.get(k));
const auth = anonClient(config).auth;

Deno.serve(createDeletionHandler({
  allowedOrigins: config.allowedOrigins,
  verifier: { getUser: (t) => auth.getUser(t) },
  serviceDb: serviceClient(config),
  userDb: (t) => userClient(config, t),
}));
