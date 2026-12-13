import type { AdminRole } from '@/types/domain';

export interface NavItem {
  path: string;
  label: string;
  /** Roles that may open this section (SUPER_ADMIN always may). */
  roles: AdminRole[];
  /** False until the phase that builds it; the page says so instead of showing fake data. */
  built: boolean;
}

const ALL: AdminRole[] = ['OPERATIONS', 'QUALITY', 'SAFETY', 'FINANCE', 'SUPPORT'];

// PRD §21 sidebar, in order.
export const NAV: NavItem[] = [
  { path: '/', label: 'Overview', roles: ALL, built: true },
  { path: '/customers', label: 'Customers', roles: ['OPERATIONS', 'SUPPORT', 'SAFETY'], built: true },
  { path: '/listeners', label: 'Listeners', roles: ['OPERATIONS', 'QUALITY'], built: false },
  { path: '/applications', label: 'Applications', roles: ['OPERATIONS'], built: false },
  { path: '/training', label: 'Training', roles: ['OPERATIONS', 'QUALITY'], built: false },
  { path: '/live-sessions', label: 'Live Sessions', roles: ['OPERATIONS', 'SAFETY'], built: false },
  { path: '/bookings', label: 'Bookings', roles: ['OPERATIONS', 'SUPPORT'], built: false },
  { path: '/payments', label: 'Payments', roles: ['FINANCE'], built: false },
  { path: '/refunds', label: 'Refunds', roles: ['FINANCE', 'SUPPORT'], built: false },
  { path: '/settlements', label: 'Settlements', roles: ['FINANCE'], built: false },
  { path: '/quality', label: 'Quality', roles: ['QUALITY'], built: false },
  { path: '/safety', label: 'Safety', roles: ['SAFETY'], built: false },
  { path: '/support', label: 'Support', roles: ['SUPPORT'], built: false },
  { path: '/storage', label: 'Storage', roles: ['OPERATIONS'], built: false },
  { path: '/analytics', label: 'Analytics', roles: ['OPERATIONS'], built: false },
  { path: '/settings', label: 'Settings', roles: ['OPERATIONS'], built: true },
  { path: '/audit-logs', label: 'Audit Logs', roles: [], built: true },
];

export function canOpen(item: NavItem, roles: readonly string[]): boolean {
  return roles.includes('SUPER_ADMIN') || item.roles.some((r) => roles.includes(r));
}

export function visibleNav(roles: readonly string[]): NavItem[] {
  return NAV.filter((i) => canOpen(i, roles));
}
