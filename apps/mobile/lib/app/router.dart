import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/presentation/auth_controller.dart';
import '../features/auth/presentation/register_screen.dart';
import '../features/auth/presentation/sign_in_screen.dart';
import '../features/auth/presentation/splash_screen.dart';
import '../features/auth/presentation/suspended_screen.dart';
import '../features/auth/presentation/verify_screen.dart';
import '../features/auth/presentation/welcome_screen.dart';
import '../features/customer/presentation/customer_shell.dart';
import '../features/listener/presentation/listener_home_screen.dart';

abstract final class Routes {
  static const splash = '/splash';
  static const welcome = '/welcome';
  static const register = '/register';
  static const verify = '/verify';
  static const signIn = '/sign-in';
  static const suspended = '/suspended';
  static const customerHome = '/customer/home';
  static const customerPeople = '/customer/people';
  static const customerBookings = '/customer/bookings';
  static const customerProfile = '/customer/profile';
  static const listenerHome = '/listener/home';

  static const publicOnly = {welcome, register, verify, signIn};
}

/// Pure routing decision, unit-tested. The server's account state decides; the UI follows.
String? resolveRedirect(AuthGate gate, String location) {
  switch (gate) {
    case AuthLoading():
    case AuthError():
      return location == Routes.splash ? null : Routes.splash;
    case SignedOut():
      if (Routes.publicOnly.contains(location)) return null;
      return Routes.welcome;
    case SignedIn(:final account):
      if (account.isSuspended) return location == Routes.suspended ? null : Routes.suspended;
      final home = account.isListener ? Routes.listenerHome : Routes.customerHome;
      if (location == Routes.splash || location == Routes.suspended || Routes.publicOnly.contains(location)) {
        return home;
      }
      if (location.startsWith('/listener') && !account.isListener) return Routes.customerHome;
      return null;
  }
}

class _GateListenable extends ChangeNotifier {
  void ping() => notifyListeners();
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _GateListenable();
  ref.listen(authControllerProvider, (_, _) => refresh.ping());
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: Routes.splash,
    refreshListenable: refresh,
    redirect: (context, state) => resolveRedirect(ref.read(authControllerProvider), state.matchedLocation),
    routes: [
      GoRoute(path: Routes.splash, builder: (_, _) => const SplashScreen()),
      GoRoute(path: Routes.welcome, builder: (_, _) => const WelcomeScreen()),
      GoRoute(path: Routes.register, builder: (_, _) => const RegisterScreen()),
      GoRoute(
        path: Routes.verify,
        builder: (_, s) => VerifyScreen(email: s.uri.queryParameters['email'] ?? ''),
      ),
      GoRoute(path: Routes.signIn, builder: (_, _) => const SignInScreen()),
      GoRoute(path: Routes.suspended, builder: (_, _) => const SuspendedScreen()),
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => CustomerShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [GoRoute(path: Routes.customerHome, builder: (_, _) => const CustomerHomeTab())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: Routes.customerPeople, builder: (_, _) => const MyPeopleTab())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: Routes.customerBookings, builder: (_, _) => const BookingsTab())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: Routes.customerProfile, builder: (_, _) => const ProfileTab())],
          ),
        ],
      ),
      GoRoute(path: Routes.listenerHome, builder: (_, _) => const ListenerHomeScreen()),
    ],
  );
});
