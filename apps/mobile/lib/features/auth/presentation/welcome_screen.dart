import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';

/// C02.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: ScreenBody(
        children: [
          const SizedBox(height: AppSpacing.xxl),
          Text('someone.', style: t.headlineMedium?.copyWith(color: AppColors.primary)),
          const SizedBox(height: AppSpacing.xxl),
          Semantics(header: true, child: Text('Everyone deserves to be heard.', style: t.displayLarge)),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Speak to a verified human listener in a private, respectful space.',
            style: t.bodyLarge?.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.xl),
          const _InfoRow(icon: Icons.verified_user_outlined, text: 'For adults aged 18 and over.'),
          const _InfoRow(
            icon: Icons.info_outline,
            text:
                'someone. is not therapy, medical care or an emergency service. '
                'If you are in danger, contact local emergency services.',
          ),
          const _InfoRow(icon: Icons.mic_none_outlined, text: 'Conversations are audio only and recorded for safety.'),
          const SizedBox(height: AppSpacing.xxl),
          PrimaryButton(label: 'Get started', onPressed: () => context.push(Routes.register)),
          const SizedBox(height: AppSpacing.md),
          OutlinedButton(onPressed: () => context.push(Routes.signIn), child: const Text('Sign in')),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 22, color: AppColors.secondary),
          const SizedBox(width: AppSpacing.md),
          Expanded(child: Text(text, style: Theme.of(context).textTheme.bodyMedium)),
        ],
      ),
    );
  }
}
