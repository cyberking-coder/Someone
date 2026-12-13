import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../../auth/presentation/auth_controller.dart';

export '../../settings/presentation/profile_tab.dart' show ProfileTab;

/// C05 bottom navigation: Home, My People, Bookings, Profile.
class CustomerShell extends StatelessWidget {
  const CustomerShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: shell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: shell.currentIndex,
        onDestinationSelected: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.people_outline), selectedIcon: Icon(Icons.people), label: 'My People'),
          NavigationDestination(
            icon: Icon(Icons.event_note_outlined),
            selectedIcon: Icon(Icons.event_note),
            label: 'Bookings',
          ),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Profile'),
        ],
      ),
    );
  }
}

class CustomerHomeTab extends ConsumerWidget {
  const CustomerHomeTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gate = ref.watch(authControllerProvider);
    final name = gate is SignedIn ? gate.account.displayName : '';
    final t = Theme.of(context).textTheme;
    return ScreenBody(
      children: [
        Text('Hi, $name.', style: t.titleLarge),
        const SizedBox(height: AppSpacing.sm),
        Semantics(header: true, child: Text("What's on your mind today?", style: t.headlineLarge)),
        const SizedBox(height: AppSpacing.xl),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Someone to Listen', style: t.headlineMedium),
                const SizedBox(height: AppSpacing.xs),
                Text('Talk to a verified human listener.', style: t.bodyLarge),
                const SizedBox(height: AppSpacing.xs),
                Text('First 3 minutes free for eligible users.', style: t.bodyMedium),
                const SizedBox(height: AppSpacing.lg),
                // Matching and calls arrive in later phases; the button says so instead of pretending.
                const FilledButton(onPressed: null, child: Text('Find someone')),
                const SizedBox(height: AppSpacing.xs),
                Text('Not available yet: listener matching is still being built.', style: t.bodySmall),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        Text('How it works', style: t.titleLarge),
        const SizedBox(height: AppSpacing.sm),
        for (final (i, s) in const [
          'Tell us what you would like to talk about.',
          'We match you with a verified, trained listener.',
          'Talk privately by audio. Calls are recorded for safety.',
        ].indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Text('${i + 1}. $s', style: t.bodyLarge),
          ),
        const SizedBox(height: AppSpacing.lg),
        Text('Safety and privacy', style: t.titleLarge),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'someone. is not therapy, medical care or an emergency service. '
          'If you are in danger, contact local emergency services.',
          style: t.bodyMedium,
        ),
      ],
    );
  }
}

class MyPeopleTab extends StatelessWidget {
  const MyPeopleTab({super.key});
  @override
  Widget build(BuildContext context) => const ScreenBody(
    children: [
      EmptyState(
        icon: Icons.people_outline,
        title: 'No saved listeners yet',
        body: 'Listeners you save after a conversation will appear here.',
      ),
    ],
  );
}

class BookingsTab extends StatelessWidget {
  const BookingsTab({super.key});
  @override
  Widget build(BuildContext context) => const ScreenBody(
    children: [
      EmptyState(
        icon: Icons.event_note_outlined,
        title: 'No bookings yet',
        body: 'Your upcoming and past conversations will appear here.',
      ),
    ],
  );
}
