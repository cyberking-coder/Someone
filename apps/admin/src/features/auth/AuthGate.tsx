import { zodResolver } from '@hookform/resolvers/zod';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { useEffect, useState, type ReactNode } from 'react';
import { useForm } from 'react-hook-form';
import { z } from 'zod';
import { FormField } from '@/components/FormField';
import { Alert } from '@/components/ui/alert';
import { Button } from '@/components/ui/button';
import { Card } from '@/components/ui/card';
import { Input } from '@/components/ui/input';
import { useServices } from '@/services/context';
import { userMessage } from '@/services/envelope';
import { isAdmin, type MfaEnrollment, type MyAccount } from '@/types/domain';
import { createContext, useContext } from 'react';

const AccountContext = createContext<MyAccount | null>(null);
export function useAccount(): MyAccount {
  const a = useContext(AccountContext);
  if (!a) throw new Error('useAccount outside AuthGate');
  return a;
}

function Centered({ children }: { children: ReactNode }) {
  return (
    <main className="flex min-h-full items-center justify-center p-6">
      <Card className="w-full max-w-md">{children}</Card>
    </main>
  );
}

/**
 * Order of checks: session → admin role (from the server) → MFA. Only an aal2 session with an
 * admin role reaches the dashboard; the database enforces the same rules on every admin call.
 */
export function AuthGate({ children }: { children: ReactNode }) {
  const { services } = useServices();
  const qc = useQueryClient();
  useEffect(
    () =>
      services.onAuthChange(async () => {
        // Settle the session first so the gate unmounts admin pages before anything refetches,
        // then drop cached admin data (no stale PII in memory after sign-out).
        const signedIn = await services.hasSession();
        qc.setQueryData(['session'], signedIn);
        if (signedIn) await qc.invalidateQueries({ predicate: (q) => q.queryKey[0] !== 'session' });
        else qc.removeQueries({ predicate: (q) => q.queryKey[0] !== 'session' });
      }),
    [services, qc],
  );

  const session = useQuery({ queryKey: ['session'], queryFn: () => services.hasSession() });
  const account = useQuery({
    queryKey: ['me'],
    queryFn: () => services.myAccount(),
    enabled: session.data === true,
    retry: false,
  });
  const mfa = useQuery({
    queryKey: ['mfa'],
    queryFn: () => services.mfaStatus(),
    enabled: session.data === true && !!account.data && isAdmin(account.data.roles),
    retry: false,
  });

  if (session.isPending) return <Centered><p role="status">Loading…</p></Centered>;
  if (!session.data) return <LoginForm />;
  if (account.isError) {
    return (
      <Centered>
        <Alert>{userMessage(account.error)}</Alert>
        <Button className="mt-4 w-full" variant="outline" onClick={() => services.signOut()}>Sign out</Button>
      </Centered>
    );
  }
  if (account.isPending) return <Centered><p role="status">Loading your account…</p></Centered>;
  if (account.data.status !== 'ACTIVE' || !isAdmin(account.data.roles)) return <NoAccess />;
  if (mfa.isPending) return <Centered><p role="status">Checking verification…</p></Centered>;
  if (mfa.isError) return <Centered><Alert>{userMessage(mfa.error)}</Alert></Centered>;
  if (mfa.data.currentLevel !== 'aal2') {
    return mfa.data.verifiedFactorId ? <MfaChallenge factorId={mfa.data.verifiedFactorId} /> : <MfaEnroll />;
  }
  return <AccountContext.Provider value={account.data}>{children}</AccountContext.Provider>;
}

const LoginSchema = z.object({
  email: z.string().trim().email('Enter a valid email address.'),
  password: z.string().min(1, 'Enter your password.'),
});

function LoginForm() {
  const { services } = useServices();
  const qc = useQueryClient();
  const [error, setError] = useState<string | null>(null);
  const { register, handleSubmit, formState } = useForm<z.infer<typeof LoginSchema>>({ resolver: zodResolver(LoginSchema) });
  const onSubmit = handleSubmit(async (v) => {
    setError(null);
    try {
      await services.signIn(v.email, v.password);
      await qc.invalidateQueries();
    } catch (e) {
      setError(userMessage(e));
    }
  });
  return (
    <Centered>
      <h1 className="mb-1 text-2xl font-semibold">someone. admin</h1>
      <p className="mb-6 text-sm text-ink-muted">Authorised staff only. Every action is logged.</p>
      <form onSubmit={onSubmit} className="flex flex-col gap-4" noValidate>
        {error && <Alert>{error}</Alert>}
        <FormField id="email" label="Email" error={formState.errors.email?.message}>
          <Input id="email" type="email" autoComplete="username" aria-invalid={!!formState.errors.email} {...register('email')} />
        </FormField>
        <FormField id="password" label="Password" error={formState.errors.password?.message}>
          <Input id="password" type="password" autoComplete="current-password" aria-invalid={!!formState.errors.password} {...register('password')} />
        </FormField>
        <Button type="submit" disabled={formState.isSubmitting}>{formState.isSubmitting ? 'Signing in…' : 'Sign in'}</Button>
      </form>
    </Centered>
  );
}

function NoAccess() {
  const { services } = useServices();
  return (
    <Centered>
      <h1 className="mb-2 text-xl font-semibold">No admin access</h1>
      <p className="mb-6 text-sm text-ink-muted">This account does not have an administrative role. Access is granted only by a super admin.</p>
      <Button variant="outline" className="w-full" onClick={() => services.signOut()}>Sign out</Button>
    </Centered>
  );
}

const CodeSchema = z.object({ code: z.string().regex(/^\d{6}$/, 'Enter the 6-digit code.') });

function CodeForm({ factorId, submitLabel }: { factorId: string; submitLabel: string }) {
  const { services } = useServices();
  const qc = useQueryClient();
  const [error, setError] = useState<string | null>(null);
  const { register, handleSubmit, formState } = useForm<z.infer<typeof CodeSchema>>({ resolver: zodResolver(CodeSchema) });
  const onSubmit = handleSubmit(async (v) => {
    setError(null);
    try {
      await services.mfaVerify(factorId, v.code);
      await qc.invalidateQueries();
    } catch (e) {
      setError(userMessage(e));
    }
  });
  return (
    <form onSubmit={onSubmit} className="flex flex-col gap-4" noValidate>
      {error && <Alert>{error}</Alert>}
      <FormField id="code" label="Authenticator code" error={formState.errors.code?.message}>
        <Input id="code" inputMode="numeric" autoComplete="one-time-code" maxLength={6} aria-invalid={!!formState.errors.code} {...register('code')} />
      </FormField>
      <Button type="submit" disabled={formState.isSubmitting}>{submitLabel}</Button>
    </form>
  );
}

function MfaChallenge({ factorId }: { factorId: string }) {
  const { services } = useServices();
  return (
    <Centered>
      <h1 className="mb-2 text-xl font-semibold">Two-step verification</h1>
      <p className="mb-6 text-sm text-ink-muted">Enter the code from your authenticator app.</p>
      <CodeForm factorId={factorId} submitLabel="Verify" />
      <Button variant="ghost" className="mt-2 w-full" onClick={() => services.signOut()}>Sign out</Button>
    </Centered>
  );
}

function MfaEnroll() {
  const { services } = useServices();
  const [enrolment, setEnrolment] = useState<MfaEnrollment | null>(null);
  const [error, setError] = useState<string | null>(null);
  const start = async () => {
    setError(null);
    try {
      setEnrolment(await services.mfaEnroll());
    } catch (e) {
      setError(userMessage(e));
    }
  };
  return (
    <Centered>
      <h1 className="mb-2 text-xl font-semibold">Set up two-step verification</h1>
      <p className="mb-6 text-sm text-ink-muted">
        Administrators must use an authenticator app (TOTP). Scan the code, then enter the 6-digit code it shows.
      </p>
      {error && <Alert>{error}</Alert>}
      {!enrolment ? (
        <Button className="w-full" onClick={start}>Start setup</Button>
      ) : (
        <div className="flex flex-col gap-4">
          <img src={enrolment.qrCode} alt="QR code for your authenticator app" className="mx-auto size-48" />
          <p className="text-center text-xs text-ink-muted">
            Can’t scan? Enter this key manually: <code className="break-all select-all">{enrolment.secret}</code>
          </p>
          <CodeForm factorId={enrolment.factorId} submitLabel="Confirm and continue" />
        </div>
      )}
      <Button variant="ghost" className="mt-2 w-full" onClick={() => services.signOut()}>Sign out</Button>
    </Centered>
  );
}
