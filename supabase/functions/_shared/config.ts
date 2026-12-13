// Environment configuration, validated once per cold start. Production refuses fake providers
// and draft-only settings (PRD §26, CLAUDE.md rule 9).
import { z } from 'zod';

export const APP_ENVS = ['local', 'test', 'development', 'staging', 'production'] as const;
export type AppEnv = (typeof APP_ENVS)[number];

export const PROVIDER_KINDS = {
  rtc: ['fake', 'livekit'],
  recording: ['fake', 'livekit-egress'],
  storage: ['fake', 'r2'],
  payments: ['fake', 'razorpay'],
  notifications: ['fake', 'fcm'],
} as const;
export type ProviderArea = keyof typeof PROVIDER_KINDS;

const providerVar = <A extends ProviderArea>(area: A) =>
  z.enum(PROVIDER_KINDS[area] as unknown as [string, ...string[]]).default('fake');

const schema = z.object({
  APP_ENV: z.enum(APP_ENVS),
  SUPABASE_URL: z.string().url(),
  SUPABASE_ANON_KEY: z.string().min(20),
  SUPABASE_SERVICE_ROLE_KEY: z.string().min(20),
  ALLOWED_ORIGINS: z.string().default(''),
  AUTH_REDIRECT_URL: z.string().url().optional(),
  RTC_PROVIDER: providerVar('rtc'),
  RECORDING_PROVIDER: providerVar('recording'),
  STORAGE_PROVIDER: providerVar('storage'),
  PAYMENTS_PROVIDER: providerVar('payments'),
  NOTIFICATIONS_PROVIDER: providerVar('notifications'),
});

export interface AppConfig {
  appEnv: AppEnv;
  supabaseUrl: string;
  anonKey: string;
  serviceRoleKey: string;
  allowedOrigins: string[];
  authRedirectUrl?: string;
  providers: Record<ProviderArea, string>;
}

export class ConfigError extends Error {
  constructor(readonly problems: string[]) {
    super(`CONFIGURATION_INVALID: ${problems.join('; ')}`);
    this.name = 'ConfigError';
  }
}

/** Fake providers are allowed only in these environments. */
export const FAKE_ALLOWED: ReadonlySet<AppEnv> = new Set(['local', 'test', 'development']);

export function loadConfig(get: (k: string) => string | undefined): AppConfig {
  const raw: Record<string, string | undefined> = {};
  for (const k of Object.keys(schema.shape)) raw[k] = get(k);
  // Supabase injects SUPABASE_* automatically; APP_ENV must be set explicitly.
  const parsed = schema.safeParse(raw);
  if (!parsed.success) {
    // Report which variables are wrong, never their values.
    throw new ConfigError(parsed.error.issues.map((i) => `${i.path.join('.')}: ${i.code}`));
  }
  const c = parsed.data;
  const providers: Record<ProviderArea, string> = {
    rtc: c.RTC_PROVIDER,
    recording: c.RECORDING_PROVIDER,
    storage: c.STORAGE_PROVIDER,
    payments: c.PAYMENTS_PROVIDER,
    notifications: c.NOTIFICATIONS_PROVIDER,
  };
  const problems: string[] = [];
  if (!FAKE_ALLOWED.has(c.APP_ENV)) {
    for (const [area, kind] of Object.entries(providers)) {
      if (kind === 'fake') {
        problems.push(`${area.toUpperCase()}_PROVIDER: fake provider refused in ${c.APP_ENV}`);
      }
    }
    if (c.ALLOWED_ORIGINS.split(',').some((o) => o.trim() === '*')) {
      problems.push(`ALLOWED_ORIGINS: wildcard refused in ${c.APP_ENV}`);
    }
    if (!c.SUPABASE_URL.startsWith('https://')) problems.push(`SUPABASE_URL: https required in ${c.APP_ENV}`);
  }
  if (problems.length) throw new ConfigError(problems);
  return {
    appEnv: c.APP_ENV,
    supabaseUrl: c.SUPABASE_URL.replace(/\/+$/, ''),
    anonKey: c.SUPABASE_ANON_KEY,
    serviceRoleKey: c.SUPABASE_SERVICE_ROLE_KEY,
    allowedOrigins: c.ALLOWED_ORIGINS.split(',').map((s) => s.trim()).filter(Boolean),
    authRedirectUrl: c.AUTH_REDIRECT_URL,
    providers,
  };
}
