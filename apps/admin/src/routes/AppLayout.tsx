import { NavLink, Outlet } from 'react-router';
import { Button } from '@/components/ui/button';
import { useAccount } from '@/features/auth/AuthGate';
import { visibleNav } from '@/lib/nav';
import { cn } from '@/lib/utils';
import { useServices } from '@/services/context';

export function AppLayout() {
  const account = useAccount();
  const { services } = useServices();
  const items = visibleNav(account.roles);
  return (
    <div className="flex min-h-full">
      <aside className="w-64 shrink-0 border-r border-border bg-surface" aria-label="Sections">
        <div className="p-6 text-xl font-semibold text-primary">someone.</div>
        <nav>
          <ul className="flex flex-col gap-0.5 px-3">
            {items.map((i) => (
              <li key={i.path}>
                <NavLink
                  to={i.path}
                  end={i.path === '/'}
                  className={({ isActive }) =>
                    cn('flex min-h-10 items-center justify-between rounded-lg px-3 text-sm', isActive ? 'bg-soft-green font-medium text-primary-dark' : 'text-ink hover:bg-background')
                  }
                >
                  <span>{i.label}</span>
                  {!i.built && <span className="text-xs text-ink-muted">later</span>}
                </NavLink>
              </li>
            ))}
          </ul>
        </nav>
      </aside>
      <div className="flex min-w-0 flex-1 flex-col">
        <header className="flex items-center justify-between border-b border-border bg-surface px-8 py-3">
          <p className="text-sm text-ink-muted">
            Signed in as <span className="font-medium text-ink">{account.display_name}</span> · {account.roles.filter((r) => r !== 'CUSTOMER').join(', ')}
          </p>
          <Button variant="outline" size="sm" onClick={() => services.signOut()}>Sign out</Button>
        </header>
        <main className="flex-1 p-8">
          <Outlet />
        </main>
      </div>
    </div>
  );
}
