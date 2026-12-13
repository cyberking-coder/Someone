import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/errors/app_failure.dart';
import '../domain/account.dart';

/// Where the user stands, as decided by the server. Drives routing.
sealed class AuthGate {
  const AuthGate();
}

class AuthLoading extends AuthGate {
  const AuthLoading();
}

class SignedOut extends AuthGate {
  const SignedOut();
}

class SignedIn extends AuthGate {
  const SignedIn(this.account);
  final AccountSummary account;
}

/// Signed in, but the account could not be loaded (offline, server error).
class AuthError extends AuthGate {
  const AuthError(this.failure);
  final AppFailure failure;
}

class AuthController extends Notifier<AuthGate> {
  StreamSubscription<bool>? _sub;

  @override
  AuthGate build() {
    final repo = ref.watch(authRepositoryProvider);
    _sub?.cancel();
    _sub = repo.sessionChanges().listen((has) => has ? refresh() : state = const SignedOut());
    ref.onDispose(() => _sub?.cancel());
    if (!repo.hasSession) return const SignedOut();
    Future.microtask(refresh);
    return const AuthLoading();
  }

  Future<void> refresh() async {
    final repo = ref.read(authRepositoryProvider);
    if (!repo.hasSession) {
      state = const SignedOut();
      return;
    }
    if (state is! SignedIn) state = const AuthLoading();
    try {
      state = SignedIn(await repo.account());
    } on AppFailure catch (f) {
      if (f.code == 'UNAUTHENTICATED') {
        await repo.signOut();
        state = const SignedOut();
      } else {
        state = AuthError(f);
      }
    }
  }

  Future<void> signIn(String email, String password) async {
    await ref.read(authRepositoryProvider).signIn(email: email, password: password);
    await refresh();
  }

  Future<void> signOut() async {
    await ref.read(authRepositoryProvider).signOut();
    state = const SignedOut();
  }
}

final authControllerProvider = NotifierProvider<AuthController, AuthGate>(AuthController.new);

final appInfoProvider = FutureProvider<AppInfo>((ref) => ref.watch(authRepositoryProvider).appInfo());
