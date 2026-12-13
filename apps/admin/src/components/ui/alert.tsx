import { AlertCircle, CheckCircle2 } from 'lucide-react';
import type { ReactNode } from 'react';
import { cn } from '@/lib/utils';

/** Status with an icon and text, never colour alone (PRD §6.5). */
export function Alert({ tone = 'error', children }: { tone?: 'error' | 'success' | 'warning'; children: ReactNode }) {
  const Icon = tone === 'success' ? CheckCircle2 : AlertCircle;
  return (
    <div
      role={tone === 'error' ? 'alert' : 'status'}
      className={cn(
        'flex items-start gap-2 rounded-[var(--radius-input)] border bg-surface p-3 text-sm',
        tone === 'error' && 'border-danger',
        tone === 'success' && 'border-success',
        tone === 'warning' && 'border-warning',
      )}
    >
      <Icon aria-hidden className={cn('mt-0.5 size-4 shrink-0', tone === 'error' ? 'text-danger' : tone === 'success' ? 'text-success' : 'text-warning')} />
      <div>{children}</div>
    </div>
  );
}
