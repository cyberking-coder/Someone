import { describe, expect, it } from 'vitest';
import { NAV, visibleNav } from '@/lib/nav';

describe('navigation', () => {
  it('lists the 17 PRD §21 sections', () => {
    expect(NAV).toHaveLength(17);
  });
  it('shows everything to SUPER_ADMIN', () => {
    expect(visibleNav(['SUPER_ADMIN'])).toHaveLength(17);
  });
  it('limits FINANCE to finance sections and hides audit logs', () => {
    const paths = visibleNav(['FINANCE']).map((n) => n.path);
    expect(paths).toEqual(['/', '/payments', '/refunds', '/settlements']);
  });
  it('shows nothing to customers or listeners', () => {
    expect(visibleNav(['CUSTOMER', 'LISTENER'])).toHaveLength(0);
  });
});
