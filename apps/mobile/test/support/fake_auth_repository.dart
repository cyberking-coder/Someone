import 'dart:async';

import 'package:someone/core/errors/app_failure.dart';
import 'package:someone/features/auth/data/auth_repository.dart';
import 'package:someone/features/auth/domain/account.dart';

/// In-memory AuthRepository for widget tests. Synthetic data only.
class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({this.account_, this.registrationOpen = true});

  AccountSummary? account_;
  bool registrationOpen;
  bool _session = false;
  final _changes = StreamController<bool>.broadcast();
  final List<RegistrationInput> registrations = [];
  AppFailure? registerFailure;
  AppFailure? signInFailure;
  int deletionRequests = 0;

  static const policies = [
    PolicyRef(id: '11111111-1111-4111-8111-111111111111', policyType: 'PRIVACY', version: 'draft-0.1'),
    PolicyRef(id: '22222222-2222-4222-8222-222222222222', policyType: 'TERMS', version: 'draft-0.1'),
  ];

  @override
  Stream<bool> sessionChanges() => _changes.stream;

  @override
  bool get hasSession => _session;

  @override
  Future<AppInfo> appInfo() async => AppInfo(
    appEnv: 'test',
    usesFakeProviders: true,
    registration: RegistrationRequirements(registrationOpen: registrationOpen, policies: policies),
  );

  @override
  Future<void> register(RegistrationInput input) async {
    if (registerFailure != null) throw registerFailure!;
    registrations.add(input);
  }

  @override
  Future<void> resendVerification(String email) async {}

  @override
  Future<void> signIn({required String email, required String password}) async {
    if (signInFailure != null) throw signInFailure!;
    _session = true;
  }

  @override
  Future<void> signOut() async {
    _session = false;
    _changes.add(false);
  }

  @override
  Future<AccountSummary> account() async {
    if (account_ == null) throw const AppFailure(code: 'UNAUTHENTICATED', message: 'Please sign in again.');
    return account_!;
  }

  @override
  Future<void> requestAccountDeletion() async {
    deletionRequests++;
    account_ = account_?.copyWith(deletionRequested: true);
  }

  @override
  Future<void> cancelAccountDeletion() async {
    account_ = account_?.copyWith(deletionRequested: false);
  }
}

AccountSummary syntheticAccount({
  List<AppRole> roles = const [AppRole.customer],
  AccountStatus status = AccountStatus.active,
}) => AccountSummary(
  id: '33333333-3333-4333-8333-333333333333',
  displayName: 'Asha',
  status: status,
  emailVerified: true,
  roles: roles,
);
