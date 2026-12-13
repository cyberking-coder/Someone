import { describe, expect, it } from 'vitest';
import { ConfigError, parseConfig } from '@/lib/config';

const b64 = (o: object) => btoa(JSON.stringify(o)).replace(/=+$/, '');
const jwt = (role: string) => `${b64({ alg: 'HS256' })}.${b64({ role, iss: 'supabase' })}.signaturesignature`;

describe('parseConfig', () => {
  const ok = { VITE_APP_ENV: 'local', VITE_SUPABASE_URL: 'http://127.0.0.1:54321/', VITE_SUPABASE_ANON_KEY: jwt('anon') };

  it('accepts a local config and trims the URL', () => {
    expect(parseConfig(ok)).toEqual({ env: 'local', supabaseUrl: 'http://127.0.0.1:54321', anonKey: ok.VITE_SUPABASE_ANON_KEY });
  });

  it('refuses a service-role JWT', () => {
    expect(() => parseConfig({ ...ok, VITE_SUPABASE_ANON_KEY: jwt('service_role') })).toThrow(ConfigError);
  });

  it('refuses an sb_secret_ key', () => {
    expect(() => parseConfig({ ...ok, VITE_SUPABASE_ANON_KEY: 'sb_secret_' + 'a'.repeat(30) })).toThrow(/service-role/);
  });

  it('requires https in production and staging', () => {
    expect(() => parseConfig({ ...ok, VITE_APP_ENV: 'production' })).toThrow(/https/);
    expect(() => parseConfig({ ...ok, VITE_APP_ENV: 'staging' })).toThrow(/https/);
  });

  it('rejects unknown environments and missing values', () => {
    try {
      parseConfig({ VITE_APP_ENV: 'prod' });
      expect.unreachable();
    } catch (e) {
      expect(e).toBeInstanceOf(ConfigError);
      expect((e as ConfigError).problems.length).toBe(3);
    }
  });
});
