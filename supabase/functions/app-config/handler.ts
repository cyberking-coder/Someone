// app-config: public, non-secret runtime configuration for clients: environment name, which
// providers are fakes (so development UIs can label fake output, PRD §26), and the emergency
// switches that affect what a client should offer.
import type { AppConfig } from '../_shared/config.ts';
import { callRpc, handler, type Rpc } from '../_shared/http.ts';
import { describeProviders } from '../_shared/providers/registry.ts';

export function createAppConfigHandler(config: AppConfig, anonDb: Rpc, logSink?: (l: string) => void) {
  return handler(
    { name: 'app-config', methods: ['GET'], allowedOrigins: config.allowedOrigins, logSink },
    async () => {
      const reqs = await callRpc<Record<string, unknown>>(anonDb, 'get_registration_requirements');
      const providers = describeProviders(config);
      return {
        data: {
          app_env: config.appEnv,
          uses_fake_providers: providers.some((p) => p.fake),
          providers,
          registration: reqs,
        },
      };
    },
  );
}
