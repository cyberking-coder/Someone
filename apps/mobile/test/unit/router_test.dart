import 'package:flutter_test/flutter_test.dart';
import 'package:someone/app/router.dart';
import 'package:someone/core/errors/app_failure.dart';
import 'package:someone/features/auth/domain/account.dart';
import 'package:someone/features/auth/presentation/auth_controller.dart';

import '../support/fake_auth_repository.dart';

void main() {
  test('signed out: only public routes', () {
    const g = SignedOut();
    expect(resolveRedirect(g, Routes.splash), Routes.welcome);
    expect(resolveRedirect(g, Routes.customerHome), Routes.welcome);
    expect(resolveRedirect(g, Routes.listenerHome), Routes.welcome);
    for (final r in Routes.publicOnly) {
      expect(resolveRedirect(g, r), isNull);
    }
  });

  test('loading and errors stay on splash', () {
    expect(resolveRedirect(const AuthLoading(), Routes.customerHome), Routes.splash);
    expect(resolveRedirect(const AuthError(AppFailure.offline), Routes.splash), isNull);
  });

  test('customer goes home and cannot open listener routes', () {
    final g = SignedIn(syntheticAccount());
    expect(resolveRedirect(g, Routes.splash), Routes.customerHome);
    expect(resolveRedirect(g, Routes.signIn), Routes.customerHome);
    expect(resolveRedirect(g, Routes.listenerHome), Routes.customerHome);
    expect(resolveRedirect(g, Routes.customerProfile), isNull);
  });

  test('listener goes to the listener dashboard', () {
    final g = SignedIn(syntheticAccount(roles: [AppRole.customer, AppRole.listener]));
    expect(resolveRedirect(g, Routes.splash), Routes.listenerHome);
    expect(resolveRedirect(g, Routes.listenerHome), isNull);
  });

  test('suspended accounts are confined to the suspended screen', () {
    final g = SignedIn(syntheticAccount(status: AccountStatus.suspended));
    for (final r in [Routes.customerHome, Routes.listenerHome, Routes.splash, Routes.customerProfile]) {
      expect(resolveRedirect(g, r), Routes.suspended);
    }
    expect(resolveRedirect(g, Routes.suspended), isNull);
  });
}
