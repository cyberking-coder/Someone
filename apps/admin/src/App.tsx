import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { useState } from 'react';
import { RouterProvider } from 'react-router';
import { EnvironmentBanner } from '@/components/EnvironmentBanner';
import { AuthGate } from '@/features/auth/AuthGate';
import type { AdminConfig } from '@/lib/config';
import { createRouter } from '@/routes/router';
import type { AdminServices } from '@/services/admin-services';
import { ServicesProvider } from '@/services/context';

export function App({ services, config }: { services: AdminServices; config: AdminConfig }) {
  const [qc] = useState(() => new QueryClient({ defaultOptions: { queries: { staleTime: 15_000, refetchOnWindowFocus: false } } }));
  const [router] = useState(createRouter);
  return (
    <ServicesProvider services={services} config={config}>
      <QueryClientProvider client={qc}>
        <div className="flex min-h-full flex-col">
          <EnvironmentBanner />
          <div className="flex-1">
            <AuthGate>
              <RouterProvider router={router} />
            </AuthGate>
          </div>
        </div>
      </QueryClientProvider>
    </ServicesProvider>
  );
}
