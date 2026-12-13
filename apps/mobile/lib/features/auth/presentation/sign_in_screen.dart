import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../domain/validators.dart';
import 'auth_controller.dart';

class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  AppFailure? _failure;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      await ref.read(authControllerProvider.notifier).signIn(_email.text, _password.text);
      // The router moves on once the server confirms the account.
    } on AppFailure catch (f) {
      if (f.code == 'EMAIL_NOT_VERIFIED' && mounted) {
        context.go(Uri(path: Routes.verify, queryParameters: {'email': _email.text.trim()}).toString());
        return;
      }
      setState(() => _failure = f);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sign in')),
      body: Form(
        key: _form,
        child: AutofillGroup(
          child: ScreenBody(
            children: [
              if (_failure != null) ...[ErrorBanner(failure: _failure!), const SizedBox(height: AppSpacing.lg)],
              TextFormField(
                key: const Key('signin.email'),
                controller: _email,
                decoration: const InputDecoration(labelText: 'Email'),
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                textInputAction: TextInputAction.next,
                validator: RegistrationValidators.email,
              ),
              const SizedBox(height: AppSpacing.lg),
              TextFormField(
                key: const Key('signin.password'),
                controller: _password,
                decoration: const InputDecoration(labelText: 'Password'),
                obscureText: true,
                autofillHints: const [AutofillHints.password],
                onFieldSubmitted: (_) => _submit(),
                validator: RegistrationValidators.signInPassword,
              ),
              const SizedBox(height: AppSpacing.xl),
              PrimaryButton(key: const Key('signin.submit'), label: 'Sign in', loading: _busy, onPressed: _submit),
              const SizedBox(height: AppSpacing.md),
              TextButton(onPressed: () => context.go(Routes.register), child: const Text('Create an account')),
            ],
          ),
        ),
      ),
    );
  }
}
