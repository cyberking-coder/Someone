import { Slot } from '@radix-ui/react-slot';
import { cva, type VariantProps } from 'class-variance-authority';
import type { ButtonHTMLAttributes } from 'react';
import { cn } from '@/lib/utils';

// shadcn/ui button pattern, styled with the someone. tokens.
const buttonVariants = cva(
  'inline-flex items-center justify-center gap-2 rounded-[var(--radius-button)] text-base font-medium transition-colors disabled:pointer-events-none disabled:opacity-50 min-h-12 px-4',
  {
    variants: {
      variant: {
        default: 'bg-primary text-surface hover:bg-primary-dark',
        outline: 'border border-primary text-primary bg-surface hover:bg-soft-green',
        ghost: 'text-primary hover:bg-soft-green',
        destructive: 'bg-danger text-surface hover:opacity-90',
      },
      size: { default: '', sm: 'min-h-10 px-3 text-sm' },
    },
    defaultVariants: { variant: 'default', size: 'default' },
  },
);

export interface ButtonProps extends ButtonHTMLAttributes<HTMLButtonElement>, VariantProps<typeof buttonVariants> {
  asChild?: boolean;
}

export function Button({ className, variant, size, asChild, ...props }: ButtonProps) {
  const Comp = asChild ? Slot : 'button';
  return <Comp className={cn(buttonVariants({ variant, size }), className)} {...props} />;
}
