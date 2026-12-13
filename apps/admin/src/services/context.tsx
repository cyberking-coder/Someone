import { createContext, useContext, type ReactNode } from 'react';
import type { AdminConfig } from '@/lib/config';
import type { AdminServices } from './admin-services';

interface Ctx {
  services: AdminServices;
  config: AdminConfig;
}
const ServicesContext = createContext<Ctx | null>(null);

export function ServicesProvider({ services, config, children }: Ctx & { children: ReactNode }) {
  return <ServicesContext.Provider value={{ services, config }}>{children}</ServicesContext.Provider>;
}

export function useServices(): Ctx {
  const c = useContext(ServicesContext);
  if (!c) throw new Error('ServicesProvider missing');
  return c;
}
