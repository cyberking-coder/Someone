import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import 'auth_controller.dart';

class SuspendedScreen extends ConsumerWidget {
  const SuspendedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: ScreenBody(
        children: [
          const SizedBox(height: AppSpacing.xxl),
          const Icon(Icons.lock_outline, size: 48, color: AppColors.textSecondary),
          const SizedBox(height: AppSpacing.lg),
          Semantics(header: true, child: Text('Your account is restricted', style: t.headlineMedium)),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'You cannot start conversations or make changes while your account is restricted. '
            'If you think this is a mistake, contact support.',
            style: t.bodyLarge,
          ),
          const SizedBox(height: AppSpacing.xl),
          OutlinedButton(
            onPressed: () => ref.read(authControllerProvider.notifier).signOut(),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
  }
}
