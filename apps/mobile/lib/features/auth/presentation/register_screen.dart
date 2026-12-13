import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../app/router.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../domain/account.dart';
import '../domain/validators.dart';
import 'auth_controller.dart';

/// C03. Every rule shown here is enforced again on the server.
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key, this.now});

  /// Injectable clock for tests.
  final DateTime Function()? now;

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  DateTime? _dob;
  String _language = 'en';
  // Consent checkboxes are never preselected (PRD C03).
  bool _termsAccepted = false;
  bool _privacyAccepted = false;
  bool _submitting = false;
  bool _showConsentError = false;
  AppFailure? _failure;
  Map<String, String> _serverFieldErrors = const {};

  DateTime _now() => (widget.now ?? DateTime.now)().toUtc();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _name.dispose();
    super.dispose();
  }

  static const _languageLabels = {'en': 'English', 'hi': 'Hindi', 'hinglish': 'Hinglish'};

  String? _serverError(String field) {
    final code = _serverFieldErrors[field];
    if (code == null) return null;
    return switch (field) {
      'email' => 'Enter a valid email address.',
      'password' => 'Choose a stronger password.',
      'display_name' => 'Check the name you entered.',
      'date_of_birth' => 'Enter a valid date of birth.',
      _ => 'Check this field.',
    };
  }

  Future<void> _pickDob() async {
    final today = RegistrationValidators.todayInIndia(_now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _dob ?? DateTime(today.year - 25, today.month, today.day),
      firstDate: DateTime(1900),
      lastDate: today,
      helpText: 'Date of birth',
      initialEntryMode: DatePickerEntryMode.input,
    );
    if (picked != null) setState(() => _dob = DateTime.utc(picked.year, picked.month, picked.day));
  }

  Future<void> _submit(RegistrationRequirements reqs) async {
    setState(() {
      _failure = null;
      _serverFieldErrors = const {};
      _showConsentError = !(_termsAccepted && _privacyAccepted);
    });
    final valid = _form.currentState!.validate();
    if (!valid || _showConsentError) return;
    setState(() => _submitting = true);
    try {
      await ref
          .read(authRepositoryProvider)
          .register(
            RegistrationInput(
              email: _email.text,
              password: _password.text,
              displayName: _name.text,
              dateOfBirth: RegistrationValidators.formatDate(_dob!),
              preferredLanguage: _language,
              acceptedPolicyIds: reqs.policies.map((p) => p.id).toList(),
            ),
          );
      if (!mounted) return;
      context.go(Uri(path: Routes.verify, queryParameters: {'email': _email.text.trim()}).toString());
    } on AppFailure catch (f) {
      setState(() {
        _failure = f;
        _serverFieldErrors = f.fieldErrors;
      });
      _form.currentState!.validate();
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = ref.watch(appInfoProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Create your account')),
      body: info.when(
        loading: () => const Center(child: CircularProgressIndicator(semanticsLabel: 'Loading')),
        error: (e, _) => ScreenBody(
          children: [
            ErrorBanner(
              failure: e is AppFailure ? e : AppFailure.unknown,
              onRetry: () => ref.invalidate(appInfoProvider),
            ),
          ],
        ),
        data: (i) => _buildForm(context, i.registration),
      ),
    );
  }

  Widget _buildForm(BuildContext context, RegistrationRequirements reqs) {
    final t = Theme.of(context).textTheme;
    final terms = reqs.policies.where((p) => p.policyType == 'TERMS').firstOrNull;
    final privacy = reqs.policies.where((p) => p.policyType == 'PRIVACY').firstOrNull;
    if (!reqs.registrationOpen || terms == null || privacy == null) {
      return ScreenBody(
        children: [
          ErrorBanner(
            failure: const AppFailure(
              code: 'REGISTRATION_CLOSED',
              message: 'New registrations are paused right now. Please try again later.',
              retryable: true,
            ),
            onRetry: () => ref.invalidate(appInfoProvider),
          ),
        ],
      );
    }
    return Form(
      key: _form,
      child: ScreenBody(
        children: [
          if (_failure != null) ...[ErrorBanner(failure: _failure!), const SizedBox(height: AppSpacing.lg)],
          TextFormField(
            key: const Key('register.email'),
            controller: _email,
            decoration: const InputDecoration(labelText: 'Email'),
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            textInputAction: TextInputAction.next,
            validator: (v) => RegistrationValidators.email(v) ?? _serverError('email'),
          ),
          const SizedBox(height: AppSpacing.lg),
          TextFormField(
            key: const Key('register.password'),
            controller: _password,
            decoration: const InputDecoration(
              labelText: 'Password',
              helperText: 'At least 10 characters with upper-case, lower-case and a number.',
              helperMaxLines: 2,
            ),
            obscureText: true,
            autofillHints: const [AutofillHints.newPassword],
            textInputAction: TextInputAction.next,
            validator: (v) => RegistrationValidators.password(v) ?? _serverError('password'),
          ),
          const SizedBox(height: AppSpacing.lg),
          TextFormField(
            key: const Key('register.name'),
            controller: _name,
            decoration: const InputDecoration(
              labelText: 'Display name',
              helperText: 'Listeners see only this name.',
            ),
            textCapitalization: TextCapitalization.words,
            validator: (v) => RegistrationValidators.displayName(v) ?? _serverError('display_name'),
          ),
          const SizedBox(height: AppSpacing.lg),
          FormField<DateTime>(
            key: const Key('register.dob'),
            validator: (_) =>
                RegistrationValidators.dateOfBirth(_dob, nowUtc: _now(), minimumAge: reqs.minimumAge) ??
                _serverError('date_of_birth'),
            builder: (field) => InkWell(
              onTap: _pickDob,
              borderRadius: BorderRadius.circular(AppRadii.input),
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: 'Date of birth',
                  errorText: field.errorText,
                  suffixIcon: const Icon(Icons.calendar_today_outlined, semanticLabel: 'Choose date'),
                ),
                child: Text(_dob == null ? 'Select' : RegistrationValidators.formatDate(_dob!)),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Semantics(
            header: true,
            child: Text('Preferred language', style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w500)),
          ),
          RadioGroup<String>(
            groupValue: _language,
            onChanged: (v) => setState(() => _language = v ?? 'en'),
            child: Column(
              key: const Key('register.language'),
              children: [
                for (final l in reqs.languages)
                  RadioListTile<String>(
                    value: l,
                    contentPadding: EdgeInsets.zero,
                    title: Text(_languageLabels[l] ?? l),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          _ConsentTile(
            key: const Key('register.terms'),
            value: _termsAccepted,
            label: 'I accept the Terms of Service (version ${terms.version})',
            draft: terms.isDraft,
            onChanged: (v) => setState(() => _termsAccepted = v),
          ),
          _ConsentTile(
            key: const Key('register.privacy'),
            value: _privacyAccepted,
            label: 'I have read the Privacy Policy (version ${privacy.version})',
            draft: privacy.isDraft,
            onChanged: (v) => setState(() => _privacyAccepted = v),
          ),
          if (_showConsentError)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text(
                'Please accept both to continue.',
                style: t.bodySmall?.copyWith(color: AppColors.error),
              ),
            ),
          const SizedBox(height: AppSpacing.xl),
          PrimaryButton(
            key: const Key('register.submit'),
            label: 'Create account',
            loading: _submitting,
            onPressed: () => _submit(reqs),
          ),
          const SizedBox(height: AppSpacing.md),
          TextButton(onPressed: () => context.go(Routes.signIn), child: const Text('I already have an account')),
        ],
      ),
    );
  }
}

class _ConsentTile extends StatelessWidget {
  const _ConsentTile({
    super.key,
    required this.value,
    required this.label,
    required this.draft,
    required this.onChanged,
  });
  final bool value;
  final String label;
  final bool draft;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return CheckboxListTile(
      value: value,
      onChanged: (v) => onChanged(v ?? false),
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      title: Text(label, style: Theme.of(context).textTheme.bodyLarge),
      subtitle: draft
          ? Text(
              'DRAFT placeholder: not legal text, development only',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.warning),
            )
          : null,
    );
  }
}
