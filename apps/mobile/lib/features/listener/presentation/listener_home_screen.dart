import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../../auth/presentation/auth_controller.dart';

/// Listener dashboard placeholder. Availability, requests and earnings arrive in Phase 2+.
class ListenerHomeScreen extends ConsumerWidget {
  const ListenerHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gate = ref.watch(authControllerProvider);
    final name = gate is SignedIn ? gate.account.displayName : '';
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Listener')),
      body: ScreenBody(
        children: [
          Text('Hi, $name.', style: t.headlineLarge),
          const SizedBox(height: AppSpacing.lg),
          const EmptyState(
            icon: Icons.headset_mic_outlined,
            title: 'Your listener dashboard is coming',
            body: 'Availability, requests and earnings will appear here in a later release.',
          ),
          OutlinedButton(
            onPressed: () => ref.read(authControllerProvider.notifier).signOut(),
            child: const Text('Sign out on all devices'),
          ),
        ],
      ),
    );
  }
}
