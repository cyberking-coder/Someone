import { screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import { account, fakeServices, renderApp } from '../support/fakes';

describe('AuthGate', () => {
  it('shows the login form without a session', async () => {
    const s = fakeServices({ session: false });
    renderApp(s);
    expect(await screen.findByRole('heading', { name: 'someone. admin' })).toBeInTheDocument();
    expect(s.myAccount).not.toHaveBeenCalled();
  });

  it('validates the login form before calling the server', async () => {
    const s = fakeServices({ session: false });
    renderApp(s);
    await userEvent.click(await screen.findByRole('button', { name: /sign in/i }));
    expect(await screen.findByText('Enter a valid email address.')).toBeInTheDocument();
    expect(s.signIn).not.toHaveBeenCalled();
  });

  it('refuses non-admin accounts', async () => {
    const s = fakeServices({ me: account(['CUSTOMER', 'LISTENER']) });
    renderApp(s);
    expect(await screen.findByRole('heading', { name: 'No admin access' })).toBeInTheDocument();
    expect(s.mfaStatus).not.toHaveBeenCalled();
  });

  it('refuses suspended admins', async () => {
    renderApp(fakeServices({ me: account(['SUPER_ADMIN'], { status: 'SUSPENDED' }) }));
    expect(await screen.findByRole('heading', { name: 'No admin access' })).toBeInTheDocument();
  });

  it('requires TOTP enrolment when the admin has no factor', async () => {
    const s = fakeServices({ mfa: { currentLevel: 'aal1', verifiedFactorId: null } });
    renderApp(s);
    expect(await screen.findByRole('heading', { name: 'Set up two-step verification' })).toBeInTheDocument();
    await userEvent.click(screen.getByRole('button', { name: 'Start setup' }));
    expect(await screen.findByRole('img', { name: /QR code/ })).toBeInTheDocument();
    await userEvent.type(screen.getByLabelText('Authenticator code'), '123456');
    await userEvent.click(screen.getByRole('button', { name: 'Confirm and continue' }));
    await waitFor(() => expect(s.mfaVerify).toHaveBeenCalledWith('f-new', '123456'));
  });

  it('challenges an enrolled admin at aal1', async () => {
    const s = fakeServices({ mfa: { currentLevel: 'aal1', verifiedFactorId: 'f1' } });
    renderApp(s);
    expect(await screen.findByRole('heading', { name: 'Two-step verification' })).toBeInTheDocument();
    expect(screen.queryByRole('navigation')).not.toBeInTheDocument();
  });

  it('opens the app at aal2', async () => {
    renderApp(fakeServices());
    expect(await screen.findByRole('heading', { name: 'Overview', level: 1 })).toBeInTheDocument();
  });
});

describe('role routing', () => {
  it('shows a forbidden page for sections outside the role', async () => {
    renderApp(fakeServices({ me: account(['FINANCE']) }), '/audit-logs');
    expect(await screen.findByRole('heading', { name: /not available for your role/i })).toBeInTheDocument();
  });

  it('labels unbuilt sections instead of showing fake data', async () => {
    renderApp(fakeServices({ me: account(['FINANCE']) }), '/payments');
    expect(await screen.findByRole('heading', { name: 'Payments', level: 1 })).toBeInTheDocument();
    expect(screen.getByText(/not built yet/i)).toBeInTheDocument();
  });
});
