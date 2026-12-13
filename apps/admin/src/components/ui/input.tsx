import type { InputHTMLAttributes } from 'react';
import { cn } from '@/lib/utils';

export function Input({ className, ...props }: InputHTMLAttributes<HTMLInputElement>) {
  return (
    <input
      className={cn(
        'w-full min-h-12 rounded-[var(--radius-input)] border border-border bg-surface px-4 text-base',
        'aria-[invalid=true]:border-danger',
        className,
      )}
      {...props}
    />
  );
}
