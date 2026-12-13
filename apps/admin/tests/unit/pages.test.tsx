import { screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import { account, fakeServices, renderApp } from '../support/fakes';

describe('Settings · emergency switches', () => {
  it('requires a reason before changing a switch', async () => {
    const s = fakeServices();
    s.listFlags.mockResolvedValue([{ key: 'registration', enabled: true, updated_at: '2026-12-13T00:00:00Z' }]);
    renderApp(s, '/settings');
    await userEvent.click(await screen.findByRole('button', { name: 'Turn off Registration' }));
    await userEvent.click(screen.getByRole('button', { name: 'Confirm' }));
    expect(await screen.findByText('Give a reason of at least 3 characters.')).toBeInTheDocument();
    expect(s.adminAction).not.toHaveBeenCalled();

    await userEvent.type(screen.getByLabelText(/Reason/), 'incident 42');
    await userEvent.click(screen.getByRole('button', { name: 'Confirm' }));
    await waitFor(() =>
      expect(s.adminAction).toHaveBeenCalledWith({ action: 'set_feature_flag', key: 'registration', enabled: false, reason: 'incident 42' }),
    );
  });
});

describe('Customers', () => {
  const hostile = '<img src=x onerror="window.__xss=1">';

  it('renders stored markup as inert text', async () => {
    const s = fakeServices();
    s.listAccounts.mockResolvedValue([
      { id: '00000000-0000-4000-8000-000000000009', display_name: hostile, email: 'a@example.test', status: 'ACTIVE', roles: ['CUSTOMER'], created_at: '2026-12-13T00:00:00Z' },
    ]);
    const { container } = renderApp(s, '/customers');
    expect(await screen.findByText(hostile)).toBeInTheDocument();
    expect(container.querySelector('img[src="x"]')).toBeNull();
    expect((window as unknown as Record<string, unknown>).__xss).toBeUndefined();
  });

  it('suspends with a reason through the admin action', async () => {
    const s = fakeServices({ me: account(['SAFETY']) });
    const target = { id: '00000000-0000-4000-8000-000000000009', display_name: 'Asha', email: 'a@example.test', status: 'ACTIVE' as const, roles: ['CUSTOMER' as const], created_at: '2026-12-13T00:00:00Z' };
    s.listAccounts.mockResolvedValue([target]);
    renderApp(s, '/customers');
    await userEvent.click(await screen.findByRole('button', { name: 'Manage Asha' }));
    await userEvent.click(screen.getByRole('button', { name: 'Suspend' }));
    expect(await screen.findByText('Give a reason of at least 3 characters.')).toBeInTheDocument();
    await userEvent.type(screen.getByLabelText('Reason (recorded in the audit log)', { selector: '#status-reason' }), 'abuse report');
    await userEvent.click(screen.getByRole('button', { name: 'Suspend' }));
    await waitFor(() =>
      expect(s.adminAction).toHaveBeenCalledWith({ action: 'set_account_status', user_id: target.id, status: 'SUSPENDED', reason: 'abuse report' }),
    );
    expect(await screen.findByText('Account suspended.')).toBeInTheDocument();
  });

  it('does not offer changes to your own account', async () => {
    const me = account(['SUPER_ADMIN']);
    const s = fakeServices({ me });
    s.listAccounts.mockResolvedValue([{ id: me.id, display_name: 'Me', email: 'me@example.test', status: 'ACTIVE', roles: ['SUPER_ADMIN'], created_at: '2026-12-13T00:00:00Z' }]);
    renderApp(s, '/customers');
    await userEvent.click(await screen.findByRole('button', { name: 'Manage Me' }));
    expect(screen.getByText('You cannot change your own account or roles.')).toBeInTheDocument();
    expect(screen.queryByRole('button', { name: 'Suspend' })).not.toBeInTheDocument();
  });
});
