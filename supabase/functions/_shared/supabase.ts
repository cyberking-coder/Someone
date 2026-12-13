// Supabase clients. The service-role client is used only for server-state helpers
// (idempotency, rate limiting) and never leaves the Edge runtime.
import { createClient, type SupabaseClient } from '@supabase/supabase-js';
import type { AppConfig } from './config.ts';

const opts = { auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false } };

export function serviceClient(c: AppConfig): SupabaseClient {
  return createClient(c.supabaseUrl, c.serviceRoleKey, opts);
}

/** A client that acts as the caller, so RLS and in-database role checks apply. */
export function userClient(c: AppConfig, accessToken: string): SupabaseClient {
  return createClient(c.supabaseUrl, c.anonKey, {
    ...opts,
    global: { headers: { Authorization: `Bearer ${accessToken}` } },
  });
}

export function anonClient(c: AppConfig): SupabaseClient {
  return createClient(c.supabaseUrl, c.anonKey, opts);
}
