import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { useState } from 'react';
import { FormField } from '@/components/FormField';
import { Alert } from '@/components/ui/alert';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Card } from '@/components/ui/card';
import { Input } from '@/components/ui/input';
import { useServices } from '@/services/context';
import { userMessage } from '@/services/envelope';
import type { FeatureFlag } from '@/types/domain';

const LABELS: Record<string, string> = {
  registration: 'Registration',
  free_trials: 'Free trials',
  instant_matching: 'Instant matching',
  scheduled_bookings: 'Scheduled bookings',
  paid_checkout: 'Paid checkout',
  new_audio_sessions: 'New audio sessions',
  new_recordings: 'New recordings',
  settlements: 'Settlements',
  maintenance_mode: 'Maintenance mode',
};

/** PRD §21.5 emergency switches. Switching off only stops new activity; it never erases entitlements or evidence. */
export function FeatureFlagsPage() {
  const { services } = useServices();
  const q = useQuery({ queryKey: ['flags'], queryFn: () => services.listFlags() });
  const [pending, setPending] = useState<FeatureFlag | null>(null);
  return (
    <section aria-labelledby="flags-title" className="flex max-w-3xl flex-col gap-6">
      <div>
        <h1 id="flags-title" className="text-3xl font-semibold">Settings · Emergency switches</h1>
        <p className="mt-1 text-sm text-ink-muted">Turning a switch off stops new activity only. Existing entitlements and evidence are never removed.</p>
      </div>
      {q.isError && <Alert>{userMessage(q.error)}</Alert>}
      {q.isPending && <p role="status">Loading switches…</p>}
      {q.data && (
        <Card className="p-0">
          <ul>
            {q.data.map((f) => (
              <li key={f.key} className="flex items-center justify-between border-b border-border p-4 last:border-0">
                <div>
                  <p className="font-medium">{LABELS[f.key] ?? f.key}</p>
                  <p className="text-xs text-ink-muted">Last changed {new Date(f.updated_at).toLocaleString('en-IN', { timeZone: 'Asia/Kolkata' })} IST</p>
                </div>
                <div className="flex items-center gap-3">
                  <Badge className={f.enabled ? 'border-success text-success' : 'text-ink-muted'}>{f.enabled ? 'On' : 'Off'}</Badge>
                  <Button size="sm" variant="outline" onClick={() => setPending(f)} aria-label={`${f.enabled ? 'Turn off' : 'Turn on'} ${LABELS[f.key] ?? f.key}`}>
                    {f.enabled ? 'Turn off' : 'Turn on'}
                  </Button>
                </div>
              </li>
            ))}
          </ul>
        </Card>
      )}
      {pending && <ConfirmFlag key={pending.key} flag={pending} onDone={() => setPending(null)} />}
    </section>
  );
}

function ConfirmFlag({ flag, onDone }: { flag: FeatureFlag; onDone: () => void }) {
  const { services } = useServices();
  const qc = useQueryClient();
  const [reason, setReason] = useState('');
  const [touched, setTouched] = useState(false);
  const m = useMutation({
    mutationFn: () => services.adminAction({ action: 'set_feature_flag', key: flag.key, enabled: !flag.enabled, reason: reason.trim() }),
    onSuccess: async () => {
      await qc.invalidateQueries({ queryKey: ['flags'] });
      onDone();
    },
  });
  const invalid = reason.trim().length < 3;
  return (
    <Card aria-labelledby="confirm-flag-title">
      <h2 id="confirm-flag-title" className="mb-3 text-lg font-semibold">
        {flag.enabled ? 'Turn off' : 'Turn on'} {LABELS[flag.key] ?? flag.key}?
      </h2>
      {m.isError && <Alert>{userMessage(m.error)}</Alert>}
      <form
        className="mt-3 flex flex-col gap-3"
        onSubmit={(e) => {
          e.preventDefault();
          setTouched(true);
          if (!invalid) m.mutate();
        }}
        noValidate
      >
        <FormField id="flag-reason" label="Reason (recorded in the audit log)" error={touched && invalid ? 'Give a reason of at least 3 characters.' : undefined}>
          <Input id="flag-reason" value={reason} onChange={(e) => setReason(e.target.value)} aria-invalid={touched && invalid} />
        </FormField>
        <div className="flex gap-2">
          <Button type="submit" disabled={m.isPending}>Confirm</Button>
          <Button type="button" variant="ghost" onClick={onDone}>Cancel</Button>
        </div>
      </form>
    </Card>
  );
}
