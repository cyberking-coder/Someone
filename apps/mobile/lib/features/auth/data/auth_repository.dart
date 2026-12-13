import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/network/api_client.dart';
import '../domain/account.dart';

/// Authentication and account access. Widgets never call Supabase directly.
abstract interface class AuthRepository {
  /// Emits whenever the signed-in session appears, refreshes or disappears.
  Stream<bool> sessionChanges();
  bool get hasSession;

  Future<AppInfo> appInfo();
  Future<void> register(RegistrationInput input);
  Future<void> resendVerification(String email);
  Future<void> signIn({required String email, required String password});

  /// Signs out on every device (revokes all refresh tokens), then clears local storage.
  Future<void> signOut();
  Future<AccountSummary> account();
  Future<void> requestAccountDeletion();
  Future<void> cancelAccountDeletion();
}

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository({required this.client, required this.api});

  final SupabaseClient client;
  final ApiClient api;

  @override
  Stream<bool> sessionChanges() => client.auth.onAuthStateChange.map((s) => s.session != null);

  @override
  bool get hasSession => client.auth.currentSession != null;

  @override
  Future<AppInfo> appInfo() async => AppInfo.fromJson(await api.get('app-config'));

  @override
  Future<void> register(RegistrationInput input) => api.post('auth-register', input.toJson());

  @override
  Future<void> resendVerification(String email) => _guardAuth(
    () => client.auth.resend(type: OtpType.signup, email: email.trim()),
    // Same message whether or not the address exists.
    swallow: const {'user_not_found', 'email_address_invalid'},
  );

  @override
  Future<void> signIn({required String email, required String password}) =>
      _guardAuth(() => client.auth.signInWithPassword(email: email.trim(), password: password));

  @override
  Future<void> signOut() async {
    try {
      await client.auth.signOut(scope: SignOutScope.global);
    } on AuthException {
      // Token already revoked (e.g. suspended): still clear the local session.
      await client.auth.signOut(scope: SignOutScope.local);
    }
  }

  @override
  Future<AccountSummary> account() async {
    final data = await _rpc('get_my_account');
    return AccountSummary.fromJson(data as Map<String, dynamic>);
  }

  @override
  Future<void> requestAccountDeletion() => api.post('request-account-deletion', {'action': 'request'});

  @override
  Future<void> cancelAccountDeletion() => api.post('request-account-deletion', {'action': 'cancel'});

  Future<Object?> _rpc(String fn) async {
    try {
      return await client.rpc<Object?>(fn);
    } on PostgrestException catch (e) {
      throw mapPostgrestError(e.code, e.message);
    } on AuthException catch (e) {
      throw mapAuthError(e.code, e.statusCode);
    } on Exception {
      throw AppFailure.offline;
    }
  }

  Future<void> _guardAuth(Future<Object?> Function() f, {Set<String> swallow = const {}}) async {
    try {
      await f();
    } on AuthException catch (e) {
      if (swallow.contains(e.code)) return;
      throw mapAuthError(e.code, e.statusCode);
    } on AppFailure {
      rethrow;
    } on Exception {
      throw AppFailure.offline;
    }
  }
}

/// Maps Supabase Auth error codes to safe, non-enumerating messages.
AppFailure mapAuthError(String? code, String? status) {
  switch (code) {
    case 'invalid_credentials':
    case 'user_not_found':
      return const AppFailure(code: 'INVALID_CREDENTIALS', message: 'Email or password is incorrect.');
    case 'email_not_confirmed':
      return const AppFailure(
        code: 'EMAIL_NOT_VERIFIED',
        message: 'Please verify your email address. Check your inbox for the link.',
      );
    case 'user_banned':
      return const AppFailure(
        code: 'ACCOUNT_RESTRICTED',
        message: 'Your account is restricted. Contact support for help.',
      );
    case 'over_request_rate_limit':
    case 'over_email_send_rate_limit':
      return const AppFailure(
        code: 'RATE_LIMITED',
        message: 'Too many attempts. Please wait and try again.',
        retryable: true,
      );
    case 'session_expired':
    case 'refresh_token_not_found':
    case 'refresh_token_already_used':
      return const AppFailure(code: 'UNAUTHENTICATED', message: 'Please sign in again.');
    default:
      if (status == '429') {
        return const AppFailure(
          code: 'RATE_LIMITED',
          message: 'Too many attempts. Please wait and try again.',
          retryable: true,
        );
      }
      return AppFailure.unknown;
  }
}

/// Only catalogued codes raised by our own SQL are shown; everything else is generic.
AppFailure mapPostgrestError(String? code, String message) {
  const known = {
    'UNAUTHENTICATED': 'Please sign in again.',
    'ACCOUNT_RESTRICTED': 'Your account is restricted. Contact support for help.',
    'PROFILE_NOT_FOUND': 'We could not find your profile.',
  };
  if (code == 'P0001' && known.containsKey(message)) {
    return AppFailure(code: message, message: known[message]!);
  }
  if (code == 'PGRST301' || code == 'PGRST303') {
    return const AppFailure(code: 'UNAUTHENTICATED', message: 'Please sign in again.');
  }
  return AppFailure.unknown;
}
