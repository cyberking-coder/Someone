import { useQuery } from '@tanstack/react-query';
import { Alert } from '@/components/ui/alert';
import { useServices } from '@/services/context';
import { userMessage } from '@/services/envelope';

/** Super admin only (enforced by RLS). Newest 100 entries. */
export function AuditLogPage() {
  const { services } = useServices();
  const q = useQuery({ queryKey: ['audit'], queryFn: () => services.listAudit() });
  return (
    <section aria-labelledby="audit-title" className="flex flex-col gap-6">
      <h1 id="audit-title" className="text-3xl font-semibold">Audit Logs</h1>
      {q.isError && <Alert>{userMessage(q.error)}</Alert>}
      {q.isPending && <p role="status">Loading…</p>}
      {q.data && q.data.length === 0 && <p className="text-ink-muted">No entries.</p>}
      {q.data && q.data.length > 0 && (
        <div className="overflow-x-auto rounded-[var(--radius-card)] border border-border bg-surface">
          <table className="w-full text-left text-sm">
            <caption className="sr-only">Audit log</caption>
            <thead className="border-b border-border text-ink-muted">
              <tr>
                <th scope="col" className="p-3 font-medium">Time (IST)</th>
                <th scope="col" className="p-3 font-medium">Action</th>
                <th scope="col" className="p-3 font-medium">Resource</th>
                <th scope="col" className="p-3 font-medium">Actor</th>
                <th scope="col" className="p-3 font-medium">Details</th>
                <th scope="col" className="p-3 font-medium">Request</th>
              </tr>
            </thead>
            <tbody>
              {q.data.map((e) => (
                <tr key={e.id} className="border-b border-border align-top last:border-0">
                  <td className="whitespace-nowrap p-3">{new Date(e.created_at).toLocaleString('en-IN', { timeZone: 'Asia/Kolkata' })}</td>
                  <td className="p-3 font-mono text-xs">{e.action}</td>
                  <td className="p-3 font-mono text-xs">{e.resource_type}/{e.resource_id ?? '—'}</td>
                  <td className="p-3 font-mono text-xs">{e.actor_id ?? 'system'}</td>
                  <td className="p-3 font-mono text-xs">{JSON.stringify(e.details)}</td>
                  <td className="p-3 font-mono text-xs">{e.request_id ?? '—'}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </section>
  );
}
