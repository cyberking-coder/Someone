// Public build configuration. The anon/publishable key is public by design; a service-role
// (secret) key must never reach a browser, so the app refuses to start with one (PRD §19, §25).
export type AppEnv = 'local' | 'test' | 'development' | 'staging' | 'production';
const ENVS: AppEnv[] = ['local', 'test', 'development', 'staging', 'production'];

export interface AdminConfig {
  env: AppEnv;
  supabaseUrl: string;
  anonKey: string;
}

export class ConfigError extends Error {
  constructor(readonly problems: string[]) {
    super(`Configuration error: ${problems.join('; ')}`);
  }
}

function looksLikeServiceRole(key: string): boolean {
  if (key.startsWith('sb_secret_')) return true;
  const part = key.split('.')[1];
  if (!part) return false;
  try {
    const json = atob(part.replace(/-/g, '+').replace(/_/g, '/'));
    return json.includes('"service_role"');
  } catch {
    return false;
  }
}

export function parseConfig(env: Record<string, string | undefined>): AdminConfig {
  const problems: string[] = [];
  const appEnv = env.VITE_APP_ENV as AppEnv | undefined;
  if (!appEnv || !ENVS.includes(appEnv)) problems.push(`VITE_APP_ENV must be one of ${ENVS.join(', ')}`);
  const url = env.VITE_SUPABASE_URL ?? '';
  let parsed: URL | null = null;
  try {
    parsed = new URL(url);
  } catch {
    problems.push('VITE_SUPABASE_URL is missing or invalid');
  }
  if (parsed && (appEnv === 'production' || appEnv === 'staging') && parsed.protocol !== 'https:') {
    problems.push(`VITE_SUPABASE_URL must use https in ${appEnv}`);
  }
  const key = env.VITE_SUPABASE_ANON_KEY ?? '';
  if (key.length < 20) problems.push('VITE_SUPABASE_ANON_KEY is missing');
  if (looksLikeServiceRole(key)) problems.push('VITE_SUPABASE_ANON_KEY is a service-role key and must never be used in the browser');
  if (problems.length || !appEnv) throw new ConfigError(problems);
  return { env: appEnv, supabaseUrl: url.replace(/\/+$/, ''), anonKey: key };
}
