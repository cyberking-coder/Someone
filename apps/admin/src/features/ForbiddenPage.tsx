import { Card } from '@/components/ui/card';

export function ForbiddenPage() {
  return (
    <Card className="max-w-xl">
      <h1 className="mb-2 text-xl font-semibold">Not available for your role</h1>
      <p className="text-sm text-ink-muted">Ask a super admin if you need access to this section.</p>
    </Card>
  );
}
