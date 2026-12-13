import { loadConfig } from '../_shared/config.ts';
import { serviceClient } from '../_shared/supabase.ts';
import { createRegisterHandler, gotrueSignUp } from './handler.ts';

const config = loadConfig((k) => Deno.env.get(k));

Deno.serve(createRegisterHandler({
  allowedOrigins: config.allowedOrigins,
  serviceDb: serviceClient(config),
  signUp: gotrueSignUp(config.supabaseUrl, config.anonKey, config.authRedirectUrl),
}));
