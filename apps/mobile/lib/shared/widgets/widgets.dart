import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/errors/app_failure.dart';
import '../../core/theme/tokens.dart';
import '../../features/auth/presentation/auth_controller.dart';

/// Standard screen frame: safe area, 20 px padding, scrolls so large text never clips.
class ScreenBody extends StatelessWidget {
  const ScreenBody({super.key, required this.children, this.crossAxisAlignment = CrossAxisAlignment.stretch});
  final List<Widget> children;
  final CrossAxisAlignment crossAxisAlignment;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.screen),
        child: Column(crossAxisAlignment: crossAxisAlignment, children: children),
      ),
    );
  }
}

/// Primary action with loading and disabled states. Keeps its label for screen readers while
/// loading.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({super.key, required this.label, required this.onPressed, this.loading = false});
  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: loading ? '$label, in progress' : label,
      excludeSemantics: true,
      child: FilledButton(
        onPressed: loading ? null : onPressed,
        child: loading
            ? const SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.surface),
              )
            : Text(label),
      ),
    );
  }
}

/// Error message with an icon and text (status is never conveyed by colour alone) and an
/// optional retry action.
class ErrorBanner extends StatelessWidget {
  const ErrorBanner({super.key, required this.failure, this.onRetry});
  final AppFailure failure;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final offline = failure.code == 'OFFLINE';
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadii.input),
          border: Border.all(color: offline ? AppColors.warning : AppColors.error),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              offline ? Icons.wifi_off_outlined : Icons.error_outline,
              color: offline ? AppColors.warning : AppColors.error,
              semanticLabel: offline ? 'Offline' : 'Error',
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(failure.message, style: AppTypography.bodySecondary.copyWith(color: AppColors.textPrimary)),
            ),
            if (onRetry != null && failure.retryable) TextButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, required this.body});
  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxl),
      child: Column(
        children: [
          Icon(icon, size: 40, color: AppColors.secondary),
          const SizedBox(height: AppSpacing.md),
          Text(title, style: Theme.of(context).textTheme.titleLarge, textAlign: TextAlign.center),
          const SizedBox(height: AppSpacing.sm),
          Text(body, style: Theme.of(context).textTheme.bodyMedium, textAlign: TextAlign.center),
        ],
      ),
    );
  }
}

/// Labels non-production builds, and says so plainly when the server uses fake providers
/// (PRD §26: fake output must be labelled in development UI). Hidden in production builds.
class EnvironmentBanner extends ConsumerWidget {
  const EnvironmentBanner({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(appConfigProvider);
    if (config.isProduction) return child;
    final info = ref.watch(appInfoProvider).valueOrNull;
    final fake = info?.usesFakeProviders ?? false;
    final text = '${config.env.name.toUpperCase()} BUILD${fake ? ' · FAKE PROVIDERS' : ''}';
    return Column(
      children: [
        Expanded(child: child),
        Material(
          color: fake ? AppColors.warning : AppColors.primaryDark,
          child: SafeArea(
            top: false,
            child: SizedBox(
              width: double.infinity,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  text,
                  textAlign: TextAlign.center,
                  style: AppTypography.caption.copyWith(color: AppColors.surface, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

extension AsyncValueX<T> on AsyncValue<T> {
  T? get valueOrNull => hasValue ? value : null;
}
