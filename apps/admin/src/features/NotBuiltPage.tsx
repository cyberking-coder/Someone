import { Card } from '@/components/ui/card';

export function NotBuiltPage({ title }: { title: string }) {
  return (
    <section className="flex max-w-3xl flex-col gap-6">
      <h1 className="text-3xl font-semibold">{title}</h1>
      <Card>
        <p className="text-sm text-ink-muted">This section is planned for a later phase and is not built yet.</p>
      </Card>
    </section>
  );
}
