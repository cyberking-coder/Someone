import type { ReactNode } from 'react';
import { createBrowserRouter, Navigate, type RouteObject } from 'react-router';
import { AccountsPage } from '@/features/accounts/AccountsPage';
import { AuditLogPage } from '@/features/audit/AuditLogPage';
import { useAccount } from '@/features/auth/AuthGate';
import { FeatureFlagsPage } from '@/features/flags/FeatureFlagsPage';
import { ForbiddenPage } from '@/features/ForbiddenPage';
import { NotBuiltPage } from '@/features/NotBuiltPage';
import { OverviewPage } from '@/features/overview/OverviewPage';
import { canOpen, NAV } from '@/lib/nav';
import { AppLayout } from './AppLayout';

const PAGES: Record<string, ReactNode> = {
  '/': <OverviewPage />,
  '/customers': <AccountsPage />,
  '/settings': <FeatureFlagsPage />,
  '/audit-logs': <AuditLogPage />,
};

/** UI-level gate for navigation only; the database enforces access on every request. */
function RoleRoute({ path, children }: { path: string; children: ReactNode }) {
  const account = useAccount();
  const item = NAV.find((n) => n.path === path);
  if (!item || !canOpen(item, account.roles)) return <ForbiddenPage />;
  return <>{children}</>;
}

export const routes: RouteObject[] = [
  {
    path: '/',
    element: <AppLayout />,
    children: [
      ...NAV.map((n) => ({
        index: n.path === '/',
        path: n.path === '/' ? undefined : n.path.slice(1),
        element: <RoleRoute path={n.path}>{PAGES[n.path] ?? <NotBuiltPage title={n.label} />}</RoleRoute>,
      })),
      { path: '*', element: <Navigate to="/" replace /> },
    ],
  },
];

export const createRouter = () => createBrowserRouter(routes);
