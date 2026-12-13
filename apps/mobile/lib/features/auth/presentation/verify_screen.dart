import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../app/router.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';

/// C04. Booking access is impossible until the email is verified: an unverified account cannot
/// sign in at all.
class VerifyScreen extends ConsumerStatefulWidget {
  const VerifyScreen({super.key, required this.email});
  final String email;

  @override
  ConsumerState<VerifyScreen> createState() => _VerifyScreenState();
}

class _VerifyScreenState extends ConsumerState<VerifyScreen> {
  static const cooldown = 60;
  int _remaining = 0;
  Timer? _timer;
  bool _sending = false;
  AppFailure? _failure;
  bool _sent = false;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _resend() async {
    setState(() {
      _sending = true;
      _failure = null;
    });
    try {
      await ref.read(authRepositoryProvider).resendVerification(widget.email);
      _sent = true;
      _startCooldown();
    } on AppFailure catch (f) {
      _failure = f;
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _startCooldown() {
    _remaining = cooldown;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _remaining--);
      if (_remaining <= 0) t.cancel();
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Verify your email')),
      body: ScreenBody(
        children: [
          const Icon(Icons.mark_email_unread_outlined, size: 48, color: AppColors.secondary),
          const SizedBox(height: AppSpacing.lg),
          Semantics(header: true, child: Text('Check your inbox', style: t.headlineMedium)),
          const SizedBox(height: AppSpacing.sm),
          Text(
            widget.email.isEmpty
                ? 'If the address can be used, we have sent a verification link. Open it on this device, then sign in.'
                : 'If ${widget.email} can be used, we have sent a verification link to it. '
                      'Open it on this device, then sign in.',
            style: t.bodyLarge,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text('The link expires after one hour. Check your spam folder too.', style: t.bodyMedium),
          const SizedBox(height: AppSpacing.xl),
          if (_failure != null) ...[ErrorBanner(failure: _failure!), const SizedBox(height: AppSpacing.md)],
          if (_sent && _failure == null)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: Row(
                children: [
                  const Icon(Icons.check_circle_outline, color: AppColors.success, semanticLabel: 'Sent'),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(child: Text('If the address can be used, a new link is on its way.', style: t.bodyMedium)),
                ],
              ),
            ),
          PrimaryButton(label: 'I have verified, sign in', onPressed: () => context.go(Routes.signIn)),
          const SizedBox(height: AppSpacing.md),
          OutlinedButton(
            onPressed: widget.email.isEmpty || _sending || _remaining > 0 ? null : _resend,
            child: Text(_remaining > 0 ? 'Resend available in $_remaining s' : 'Resend verification email'),
          ),
        ],
      ),
    );
  }
}
