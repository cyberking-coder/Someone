export type AdminRole = 'SUPER_ADMIN' | 'OPERATIONS' | 'QUALITY' | 'SAFETY' | 'FINANCE' | 'SUPPORT';
export type AppRole = 'CUSTOMER' | 'LISTENER' | AdminRole;
export const ADMIN_ROLES: AdminRole[] = ['SUPER_ADMIN', 'OPERATIONS', 'QUALITY', 'SAFETY', 'FINANCE', 'SUPPORT'];
export const ALL_ROLES: AppRole[] = ['CUSTOMER', 'LISTENER', ...ADMIN_ROLES];
export type AccountStatus = 'ACTIVE' | 'SUSPENDED' | 'DELETION_PENDING' | 'DELETED';

export interface MyAccount {
  id: string;
  display_name: string;
  status: AccountStatus;
  roles: AppRole[];
  email_verified: boolean;
  mfa_verified: boolean;
}

export interface AccountRow {
  id: string;
  display_name: string;
  email: string;
  status: AccountStatus;
  roles: AppRole[];
  created_at: string;
}

export interface FeatureFlag {
  key: string;
  enabled: boolean;
  updated_at: string;
}

export interface AuditEntry {
  id: string;
  actor_id: string | null;
  action: string;
  resource_type: string;
  resource_id: string | null;
  request_id: string | null;
  details: Record<string, unknown>;
  created_at: string;
}

export interface MfaStatus {
  currentLevel: 'aal1' | 'aal2' | null;
  verifiedFactorId: string | null;
}

export interface MfaEnrollment {
  factorId: string;
  qrCode: string;
  secret: string;
}

export type AdminAction =
  | { action: 'grant_role' | 'revoke_role'; user_id: string; role: AppRole; reason: string }
  | { action: 'set_account_status'; user_id: string; status: 'ACTIVE' | 'SUSPENDED'; reason: string }
  | { action: 'set_feature_flag'; key: string; enabled: boolean; reason: string };

export const isAdmin = (roles: readonly string[]) => roles.some((r) => (ADMIN_ROLES as string[]).includes(r));
