import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../../auth/presentation/auth_controller.dart';

/// C26 (subset): account details, sign out everywhere, account deletion request (PRD §8.4).
class ProfileTab extends ConsumerStatefulWidget {
  const ProfileTab({super.key});

  @override
  ConsumerState<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends ConsumerState<ProfileTab> {
  bool _busy = false;
  AppFailure? _failure;

  Future<void> _run(Future<void> Function() f) async {
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      await f();
      await ref.read(authControllerProvider.notifier).refresh();
    } on AppFailure catch (e) {
      setState(() => _failure = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmDeletion() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Request account deletion?'),
        content: const Text(
          'We will process your request and confirm by email. Some records, such as safety evidence '
          'under an active hold and financial records we must keep by law, may be retained for the '
          'required period. You can cancel while the request is pending.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep my account')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Request deletion'),
          ),
        ],
      ),
    );
    if (ok == true) await _run(() => ref.read(authRepositoryProvider).requestAccountDeletion());
  }

  @override
  Widget build(BuildContext context) {
    final gate = ref.watch(authControllerProvider);
    if (gate is! SignedIn) return const SizedBox.shrink();
    final a = gate.account;
    final t = Theme.of(context).textTheme;
    return ScreenBody(
      children: [
        Semantics(header: true, child: Text('Profile', style: t.headlineLarge)),
        const SizedBox(height: AppSpacing.lg),
        if (_failure != null) ...[ErrorBanner(failure: _failure!), const SizedBox(height: AppSpacing.md)],
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(a.displayName, style: t.titleLarge),
                const SizedBox(height: AppSpacing.xs),
                Row(
                  children: [
                    Icon(
                      a.emailVerified ? Icons.verified_outlined : Icons.error_outline,
                      size: 18,
                      color: a.emailVerified ? AppColors.success : AppColors.warning,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Text(a.emailVerified ? 'Email verified' : 'Email not verified', style: t.bodyMedium),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        OutlinedButton(
          onPressed: _busy ? null : () => ref.read(authControllerProvider.notifier).signOut(),
          child: const Text('Sign out on all devices'),
        ),
        const SizedBox(height: AppSpacing.xl),
        const Divider(),
        const SizedBox(height: AppSpacing.md),
        if (a.deletionRequested) ...[
          Text('Account deletion requested. We will contact you by email.', style: t.bodyLarge),
          const SizedBox(height: AppSpacing.sm),
          TextButton(
            onPressed: _busy ? null : () => _run(() => ref.read(authRepositoryProvider).cancelAccountDeletion()),
            child: const Text('Cancel deletion request'),
          ),
        ] else
          TextButton(
            key: const Key('profile.delete'),
            onPressed: _busy ? null : _confirmDeletion,
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Request account deletion'),
          ),
      ],
    );
  }
}
