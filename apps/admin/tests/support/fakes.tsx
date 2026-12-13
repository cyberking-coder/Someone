import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { render } from '@testing-library/react';
import type { ReactNode } from 'react';
import { createMemoryRouter, RouterProvider } from 'react-router';
import { vi } from 'vitest';
import { AuthGate } from '@/features/auth/AuthGate';
import type { AdminConfig } from '@/lib/config';
import { routes } from '@/routes/router';
import type { AdminServices } from '@/services/admin-services';
import { ServicesProvider } from '@/services/context';
import type { AccountRow, AppRole, AuditEntry, FeatureFlag, MfaStatus, MyAccount } from '@/types/domain';

export const TEST_CONFIG: AdminConfig = { env: 'test', supabaseUrl: 'http://127.0.0.1:54321', anonKey: 'x'.repeat(40) };

export function account(roles: AppRole[], over: Partial<MyAccount> = {}): MyAccount {
  return {
    id: '00000000-0000-4000-8000-000000000001',
    display_name: 'Test Admin',
    status: 'ACTIVE',
    roles,
    email_verified: true,
    mfa_verified: true,
    ...over,
  };
}

export function fakeServices(opts: { session?: boolean; me?: MyAccount; mfa?: MfaStatus } = {}) {
  const s = {
    hasSession: vi.fn(async () => opts.session ?? true),
    onAuthChange: vi.fn(() => () => {}),
    signIn: vi.fn(async () => {}),
    signOut: vi.fn(async () => {}),
    mfaStatus: vi.fn(async () => opts.mfa ?? { currentLevel: 'aal2' as const, verifiedFactorId: 'f1' }),
    mfaEnroll: vi.fn(async () => ({ factorId: 'f-new', qrCode: 'data:image/svg+xml;base64,PHN2Zy8+', secret: 'JBSWY3DPEHPK3PXP' })),
    mfaVerify: vi.fn(async () => {}),
    myAccount: vi.fn(async () => opts.me ?? account(['SUPER_ADMIN'])),
    listAccounts: vi.fn<(search: string) => Promise<AccountRow[]>>(async () => []),
    listFlags: vi.fn(async (): Promise<FeatureFlag[]> => []),
    listAudit: vi.fn(async (): Promise<AuditEntry[]> => []),
    adminAction: vi.fn(async () => ({ ok: true })),
  } satisfies AdminServices;
  return s;
}

export function renderApp(services: AdminServices, path = '/') {
  const qc = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  const router = createMemoryRouter(routes, { initialEntries: [path] });
  return render(
    <Wrap services={services} qc={qc}>
      <AuthGate>
        <RouterProvider router={router} />
      </AuthGate>
    </Wrap>,
  );
}

function Wrap({ services, qc, children }: { services: AdminServices; qc: QueryClient; children: ReactNode }) {
  return (
    <ServicesProvider services={services} config={TEST_CONFIG}>
      <QueryClientProvider client={qc}>{children}</QueryClientProvider>
    </ServicesProvider>
  );
}
