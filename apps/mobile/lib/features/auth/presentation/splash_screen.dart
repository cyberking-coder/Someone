import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import 'auth_controller.dart';

/// C01: wordmark on the ivory background while the session is restored. No artificial delay:
/// the router leaves this screen as soon as the server answers.
class SplashScreen extends ConsumerWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gate = ref.watch(authControllerProvider);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.screen),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                label: 'someone.',
                child: Text('someone.', textAlign: TextAlign.center, style: Theme.of(context).textTheme.displayLarge),
              ),
              const SizedBox(height: AppSpacing.xl),
              if (gate is AuthError) ...[
                ErrorBanner(
                  failure: gate.failure,
                  onRetry: () => ref.read(authControllerProvider.notifier).refresh(),
                ),
                const SizedBox(height: AppSpacing.md),
                TextButton(
                  onPressed: () => ref.read(authControllerProvider.notifier).signOut(),
                  child: const Text('Sign out'),
                ),
              ] else
                const Center(child: CircularProgressIndicator(semanticsLabel: 'Loading')),
            ],
          ),
        ),
      ),
    );
  }
}
