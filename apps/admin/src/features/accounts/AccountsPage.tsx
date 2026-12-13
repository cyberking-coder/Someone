import { zodResolver } from '@hookform/resolvers/zod';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { useState } from 'react';
import { useForm } from 'react-hook-form';
import { z } from 'zod';
import { FormField } from '@/components/FormField';
import { Alert } from '@/components/ui/alert';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Card } from '@/components/ui/card';
import { Input } from '@/components/ui/input';
import { useAccount } from '@/features/auth/AuthGate';
import { useServices } from '@/services/context';
import { userMessage } from '@/services/envelope';
import { ALL_ROLES, type AccountRow, type AdminAction, type AppRole } from '@/types/domain';

const Reason = z.string().trim().min(3, 'Give a reason of at least 3 characters.').max(500);

export function AccountsPage() {
  const { services } = useServices();
  const [search, setSearch] = useState('');
  const [submitted, setSubmitted] = useState('');
  const [selected, setSelected] = useState<AccountRow | null>(null);
  const q = useQuery({ queryKey: ['accounts', submitted], queryFn: () => services.listAccounts(submitted) });

  return (
    <section aria-labelledby="accounts-title" className="flex flex-col gap-6">
      <h1 id="accounts-title" className="text-3xl font-semibold">Customers</h1>
      <form
        role="search"
        className="flex max-w-xl gap-2"
        onSubmit={(e) => {
          e.preventDefault();
          setSubmitted(search.trim());
        }}
      >
        <label htmlFor="account-search" className="sr-only">Search by name or email</label>
        <Input id="account-search" placeholder="Search by name or email" value={search} onChange={(e) => setSearch(e.target.value)} />
        <Button type="submit">Search</Button>
      </form>

      {q.isError && <Alert>{userMessage(q.error)}</Alert>}
      {q.isPending && <p role="status">Loading accounts…</p>}
      {q.data && q.data.length === 0 && <p className="text-ink-muted">No accounts match.</p>}
      {q.data && q.data.length > 0 && (
        <div className="overflow-x-auto rounded-[var(--radius-card)] border border-border bg-surface">
          <table className="w-full text-left text-sm">
            <caption className="sr-only">Accounts</caption>
            <thead className="border-b border-border text-ink-muted">
              <tr>
                <th scope="col" className="p-3 font-medium">Name</th>
                <th scope="col" className="p-3 font-medium">Email</th>
                <th scope="col" className="p-3 font-medium">Status</th>
                <th scope="col" className="p-3 font-medium">Roles</th>
                <th scope="col" className="p-3 font-medium"><span className="sr-only">Actions</span></th>
              </tr>
            </thead>
            <tbody>
              {q.data.map((a) => (
                <tr key={a.id} className="border-b border-border last:border-0">
                  {/* Rendered as text: React escapes it, so stored markup cannot execute. */}
                  <td className="p-3">{a.display_name}</td>
                  <td className="p-3">{a.email}</td>
                  <td className="p-3">
                    <Badge className={a.status === 'ACTIVE' ? 'border-success text-success' : 'border-danger text-danger'}>{a.status}</Badge>
                  </td>
                  <td className="p-3">{a.roles.join(', ')}</td>
                  <td className="p-3 text-right">
                    <Button size="sm" variant="outline" onClick={() => setSelected(a)} aria-label={`Manage ${a.display_name}`}>
                      Manage
                    </Button>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
      {selected && <ManageAccount key={selected.id} account={selected} onClose={() => setSelected(null)} />}
    </section>
  );
}

function ManageAccount({ account, onClose }: { account: AccountRow; onClose: () => void }) {
  const me = useAccount();
  const { services } = useServices();
  const qc = useQueryClient();
  const [done, setDone] = useState<string | null>(null);
  const mutation = useMutation({
    mutationFn: (body: AdminAction) => services.adminAction(body),
    onSuccess: async (_d, body) => {
      setDone(body.action === 'set_account_status' ? `Account ${body.status === 'SUSPENDED' ? 'suspended' : 'reinstated'}.` : 'Role updated.');
      await qc.invalidateQueries({ queryKey: ['accounts'] });
    },
  });
  const isSelf = account.id === me.id;
  const canChangeStatus = me.roles.some((r) => r === 'SUPER_ADMIN' || r === 'OPERATIONS' || r === 'SAFETY');

  const statusForm = useForm<{ reason: string }>({ resolver: zodResolver(z.object({ reason: Reason })) });
  const roleForm = useForm<{ role: AppRole; op: 'grant_role' | 'revoke_role'; reason: string }>({
    resolver: zodResolver(z.object({ role: z.enum(ALL_ROLES as [AppRole, ...AppRole[]]), op: z.enum(['grant_role', 'revoke_role']), reason: Reason })),
    defaultValues: { role: 'LISTENER', op: 'grant_role' },
  });
  const nextStatus = account.status === 'SUSPENDED' ? 'ACTIVE' : 'SUSPENDED';

  return (
    <Card className="max-w-2xl" aria-labelledby="manage-title">
      <div className="mb-4 flex items-start justify-between">
        <h2 id="manage-title" className="text-xl font-semibold">Manage {account.display_name}</h2>
        <Button variant="ghost" size="sm" onClick={onClose}>Close</Button>
      </div>
      {isSelf && <Alert tone="warning">You cannot change your own account or roles.</Alert>}
      {mutation.isError && <Alert>{userMessage(mutation.error)}</Alert>}
      {done && !mutation.isError && <Alert tone="success">{done}</Alert>}

      {canChangeStatus && !isSelf && (account.status === 'ACTIVE' || account.status === 'SUSPENDED') && (
        <form
          className="mt-4 flex flex-col gap-3"
          onSubmit={statusForm.handleSubmit((v) =>
            mutation.mutate({ action: 'set_account_status', user_id: account.id, status: nextStatus, reason: v.reason }),
          )}
          noValidate
        >
          <h3 className="font-semibold">{nextStatus === 'SUSPENDED' ? 'Suspend account' : 'Reinstate account'}</h3>
          <p className="text-sm text-ink-muted">
            {nextStatus === 'SUSPENDED' ? 'Signs the person out on every device and blocks all changes.' : 'Restores normal access.'}
          </p>
          <FormField id="status-reason" label="Reason (recorded in the audit log)" error={statusForm.formState.errors.reason?.message}>
            <Input id="status-reason" aria-invalid={!!statusForm.formState.errors.reason} {...statusForm.register('reason')} />
          </FormField>
          <Button type="submit" variant={nextStatus === 'SUSPENDED' ? 'destructive' : 'default'} disabled={mutation.isPending}>
            {nextStatus === 'SUSPENDED' ? 'Suspend' : 'Reinstate'}
          </Button>
        </form>
      )}

      {!isSelf && (
        <form
          className="mt-6 flex flex-col gap-3"
          onSubmit={roleForm.handleSubmit((v) => mutation.mutate({ action: v.op, user_id: account.id, role: v.role, reason: v.reason }))}
          noValidate
        >
          <h3 className="font-semibold">Roles</h3>
          <div className="flex gap-3">
            <FormField id="role-op" label="Change">
              <select id="role-op" className="min-h-12 rounded-[var(--radius-input)] border border-border bg-surface px-3" {...roleForm.register('op')}>
                <option value="grant_role">Grant</option>
                <option value="revoke_role">Revoke</option>
              </select>
            </FormField>
            <FormField id="role-role" label="Role">
              <select id="role-role" className="min-h-12 rounded-[var(--radius-input)] border border-border bg-surface px-3" {...roleForm.register('role')}>
                {ALL_ROLES.map((r) => (
                  <option key={r} value={r}>{r}</option>
                ))}
              </select>
            </FormField>
          </div>
          <FormField id="role-reason" label="Reason (recorded in the audit log)" error={roleForm.formState.errors.reason?.message}>
            <Input id="role-reason" aria-invalid={!!roleForm.formState.errors.reason} {...roleForm.register('reason')} />
          </FormField>
          <p className="text-xs text-ink-muted">The server decides whether your role may make this change.</p>
          <Button type="submit" variant="outline" disabled={mutation.isPending}>Apply role change</Button>
        </form>
      )}
    </Card>
  );
}
