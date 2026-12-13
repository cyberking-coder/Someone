import { useServices } from '@/services/context';

/** Labels every non-production build (PRD §26). */
export function EnvironmentBanner() {
  const { config } = useServices();
  if (config.env === 'production') return null;
  return (
    <div role="note" className="bg-warning px-4 py-1 text-center text-xs font-semibold text-surface">
      {config.env.toUpperCase()} ENVIRONMENT · synthetic data only · fake providers may be active
    </div>
  );
}
