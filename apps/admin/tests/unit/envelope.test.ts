import { describe, expect, it } from 'vitest';
import { ApiError, fromPostgrest, parseEnvelope, userMessage } from '@/services/envelope';

describe('envelope', () => {
  it('returns data on success', () => {
    expect(parseEnvelope({ success: true, data: { a: 1 }, requestId: 'r' })).toEqual({ a: 1 });
  });

  it('throws ApiError carrying the server safe message and request ID', () => {
    try {
      parseEnvelope({ success: false, error: { code: 'MFA_REQUIRED', message: 'raw', retryable: false }, requestId: 'r' });
      expect.unreachable();
    } catch (e) {
      expect(e).toBeInstanceOf(ApiError);
      expect((e as ApiError).code).toBe('MFA_REQUIRED');
      expect((e as ApiError).requestId).toBe('r');
    }
  });

  it('rejects malformed bodies', () => {
    expect(() => parseEnvelope('<html>')).toThrow(ApiError);
    expect(() => parseEnvelope({ data: 1 })).toThrow(ApiError);
  });

  it('never surfaces raw SQL errors', () => {
    const e = fromPostgrest({ code: '23505', message: 'duplicate key value violates unique constraint "profiles_pkey"' });
    expect(userMessage(e)).not.toMatch(/profiles|constraint|duplicate/);
    expect(fromPostgrest({ code: 'P0001', message: 'MFA_REQUIRED' }).code).toBe('MFA_REQUIRED');
    expect(fromPostgrest({ code: '42501', message: 'permission denied for table x' }).code).toBe('FORBIDDEN');
    expect(userMessage(new Error('boom'))).not.toContain('boom');
  });
});
