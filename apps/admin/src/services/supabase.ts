import { createClient } from '@supabase/supabase-js';
import type { AdminConfig } from '@/lib/config';

/**
 * Browser client with the public anon key only. The session lives in sessionStorage so it ends
 * with the tab; admin access also requires an MFA-verified (aal2) session.
 */
export function createBrowserClient(config: AdminConfig) {
  return createClient(config.supabaseUrl, config.anonKey, {
    auth: {
      storage: window.sessionStorage,
      persistSession: true,
      autoRefreshToken: true,
      detectSessionInUrl: false,
      flowType: 'pkce',
    },
  });
}
