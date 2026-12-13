import { Card } from '@/components/ui/card';
import { useAccount } from '@/features/auth/AuthGate';
import { useServices } from '@/services/context';

/** PRD §21.1 metrics need sessions, payments and safety data (Phases 2–5). No placeholder numbers are shown. */
export function OverviewPage() {
  const account = useAccount();
  const { config } = useServices();
  return (
    <section aria-labelledby="overview-title" className="flex max-w-3xl flex-col gap-6">
      <h1 id="overview-title" className="text-3xl font-semibold">Overview</h1>
      <Card>
        <h2 className="mb-2 text-lg font-semibold">Welcome, {account.display_name}</h2>
        <p className="text-sm text-ink-muted">Environment: {config.env}. Your session is verified with two-step verification.</p>
      </Card>
      <Card>
        <h2 className="mb-2 text-lg font-semibold">Operational metrics</h2>
        <p className="text-sm text-ink-muted">
          Metrics such as live sessions, matching time, revenue and safety cases will appear here once those features exist.
          Until then nothing is shown, rather than estimates.
        </p>
      </Card>
    </section>
  );
}
