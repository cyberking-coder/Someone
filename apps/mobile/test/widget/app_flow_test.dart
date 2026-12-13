import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:someone/app/app.dart';
import 'package:someone/app/providers.dart';
import 'package:someone/core/config/app_config.dart';
import 'package:someone/core/errors/app_failure.dart';
import 'package:someone/features/auth/domain/account.dart';
import 'package:someone/features/auth/presentation/register_screen.dart';

import '../support/fake_auth_repository.dart';

final _config = AppConfig(
  env: AppEnv.test,
  supabaseUrl: Uri.parse('http://127.0.0.1:54321'),
  supabaseAnonKey: 'anon-key-placeholder-for-tests',
);

Widget app(FakeAuthRepository repo, {Widget? home}) => ProviderScope(
  overrides: [
    appConfigProvider.overrideWithValue(_config),
    authRepositoryProvider.overrideWithValue(repo),
  ],
  child: home ?? const SomeoneApp(),
);

Future<void> setSmallPhone(WidgetTester t, {double textScale = 1.0}) async {
  t.view.physicalSize = const Size(320, 568);
  t.view.devicePixelRatio = 1.0;
  t.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
}

void main() {
  testWidgets('signed-out user lands on Welcome with adult-only, non-clinical notice', (t) async {
    await t.pumpWidget(app(FakeAuthRepository()));
    await t.pumpAndSettle();
    expect(find.text('Everyone deserves to be heard.'), findsOneWidget);
    expect(find.textContaining('18 and over'), findsOneWidget);
    expect(find.textContaining('not therapy'), findsOneWidget);
    expect(find.text('Get started'), findsOneWidget);
    // Development builds are labelled, including fake providers.
    expect(find.text('TEST BUILD · FAKE PROVIDERS'), findsOneWidget);
  });

  testWidgets('sign in routes a customer to Home; listener to the dashboard', (t) async {
    final repo = FakeAuthRepository(account_: syntheticAccount());
    await t.pumpWidget(app(repo));
    await t.pumpAndSettle();
    await t.tap(find.text('Sign in'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('signin.email')), 'asha@example.test');
    await t.enterText(find.byKey(const Key('signin.password')), 'Correct-horse-9');
    await t.tap(find.byKey(const Key('signin.submit')));
    await t.pumpAndSettle();
    expect(find.text('Hi, Asha.'), findsOneWidget);
    expect(find.text("What's on your mind today?"), findsOneWidget);
    // No fabricated availability: the CTA is honestly disabled.
    final cta = t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Find someone'));
    expect(cta.onPressed, isNull);

    final listener = FakeAuthRepository(account_: syntheticAccount(roles: [AppRole.customer, AppRole.listener]));
    await t.pumpWidget(app(listener));
    await t.pumpAndSettle();
    await t.tap(find.text('Sign in'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('signin.email')), 'l@example.test');
    await t.enterText(find.byKey(const Key('signin.password')), 'Correct-horse-9');
    await t.tap(find.byKey(const Key('signin.submit')));
    await t.pumpAndSettle();
    expect(find.text('Your listener dashboard is coming'), findsOneWidget);
  });

  testWidgets('wrong credentials show a non-enumerating message', (t) async {
    final repo = FakeAuthRepository()
      ..signInFailure = const AppFailure(code: 'INVALID_CREDENTIALS', message: 'Email or password is incorrect.');
    await t.pumpWidget(app(repo));
    await t.pumpAndSettle();
    await t.tap(find.text('Sign in'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('signin.email')), 'nobody@example.test');
    await t.enterText(find.byKey(const Key('signin.password')), 'whatever');
    await t.tap(find.byKey(const Key('signin.submit')));
    await t.pumpAndSettle();
    expect(find.text('Email or password is incorrect.'), findsOneWidget);
  });

  testWidgets('unverified email is sent to the verification screen', (t) async {
    final repo = FakeAuthRepository()
      ..signInFailure = const AppFailure(code: 'EMAIL_NOT_VERIFIED', message: 'Please verify your email address.');
    await t.pumpWidget(app(repo));
    await t.pumpAndSettle();
    await t.tap(find.text('Sign in'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('signin.email')), 'new@example.test');
    await t.enterText(find.byKey(const Key('signin.password')), 'Correct-horse-9');
    await t.tap(find.byKey(const Key('signin.submit')));
    await t.pumpAndSettle();
    expect(find.text('Check your inbox'), findsOneWidget);
    expect(find.textContaining('If new@example.test can be used'), findsOneWidget);
  });

  testWidgets('suspended account sees only the restricted screen', (t) async {
    final repo = FakeAuthRepository(account_: syntheticAccount(status: AccountStatus.suspended));
    await t.pumpWidget(app(repo));
    await t.pumpAndSettle();
    await t.tap(find.text('Sign in'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('signin.email')), 's@example.test');
    await t.enterText(find.byKey(const Key('signin.password')), 'Correct-horse-9');
    await t.tap(find.byKey(const Key('signin.submit')));
    await t.pumpAndSettle();
    expect(find.text('Your account is restricted'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('profile: deletion request needs confirmation and can be cancelled', (t) async {
    final repo = FakeAuthRepository(account_: syntheticAccount());
    await t.pumpWidget(app(repo));
    await t.pumpAndSettle();
    await t.tap(find.text('Sign in'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('signin.email')), 'asha@example.test');
    await t.enterText(find.byKey(const Key('signin.password')), 'Correct-horse-9');
    await t.tap(find.byKey(const Key('signin.submit')));
    await t.pumpAndSettle();
    await t.tap(find.text('Profile'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('profile.delete')));
    await t.pumpAndSettle();
    await t.tap(find.text('Keep my account'));
    await t.pumpAndSettle();
    expect(repo.deletionRequests, 0);
    await t.tap(find.byKey(const Key('profile.delete')));
    await t.pumpAndSettle();
    await t.tap(find.text('Request deletion'));
    await t.pumpAndSettle();
    expect(repo.deletionRequests, 1);
    expect(find.text('Cancel deletion request'), findsOneWidget);
  });

  group('registration', () {
    Future<void> openRegister(WidgetTester t, FakeAuthRepository repo) async {
      await t.pumpWidget(app(repo, home: null));
      await t.pumpAndSettle();
      await t.tap(find.text('Get started'));
      await t.pumpAndSettle();
    }

    Future<void> fillValid(WidgetTester t, {String dob = '03/10/1994'}) async {
      await t.enterText(find.byKey(const Key('register.email')), 'asha@example.test');
      await t.enterText(find.byKey(const Key('register.password')), 'Correct-horse-9');
      await t.enterText(find.byKey(const Key('register.name')), 'Asha');
      await t.ensureVisible(find.byKey(const Key('register.dob')));
      await t.tap(find.byKey(const Key('register.dob')));
      await t.pumpAndSettle();
      await t.enterText(find.descendant(of: find.byType(Dialog), matching: find.byType(TextField)), dob);
      await t.tap(find.text('OK'));
      await t.pumpAndSettle();
    }

    testWidgets('consent boxes start unchecked and are required', (t) async {
      final repo = FakeAuthRepository();
      await openRegister(t, repo);
      final boxes = t.widgetList<CheckboxListTile>(find.byType(CheckboxListTile)).toList();
      expect(boxes, hasLength(2));
      expect(boxes.every((b) => b.value == false), isTrue);
      expect(find.textContaining('DRAFT placeholder'), findsNWidgets(2));
      await fillValid(t);
      await t.ensureVisible(find.byKey(const Key('register.submit')));
      await t.tap(find.byKey(const Key('register.submit')));
      await t.pumpAndSettle();
      expect(find.text('Please accept both to continue.'), findsOneWidget);
      expect(repo.registrations, isEmpty);
    });

    testWidgets('valid registration sends accepted policy ids and goes to verify', (t) async {
      final repo = FakeAuthRepository();
      await openRegister(t, repo);
      await fillValid(t);
      await t.ensureVisible(find.byKey(const Key('register.terms')));
      await t.tap(find.byKey(const Key('register.terms')));
      await t.tap(find.byKey(const Key('register.privacy')));
      await t.ensureVisible(find.byKey(const Key('register.submit')));
      await t.tap(find.byKey(const Key('register.submit')));
      await t.pumpAndSettle();
      expect(repo.registrations, hasLength(1));
      final r = repo.registrations.single;
      expect(r.dateOfBirth, '1994-03-10');
      expect(r.acceptedPolicyIds.toSet(), FakeAuthRepository.policies.map((p) => p.id).toSet());
      expect(find.text('Check your inbox'), findsOneWidget);
    });

    testWidgets('underage date of birth is refused before submitting', (t) async {
      final repo = FakeAuthRepository();
      await t.pumpWidget(app(repo, home: null));
      await t.pumpAndSettle();
      await t.tap(find.text('Get started'));
      await t.pumpAndSettle();
      final now = DateTime.now().toUtc();
      final y = now.year - 17;
      await fillValid(t, dob: '01/01/$y');
      await t.ensureVisible(find.byKey(const Key('register.terms')));
      await t.tap(find.byKey(const Key('register.terms')));
      await t.tap(find.byKey(const Key('register.privacy')));
      await t.ensureVisible(find.byKey(const Key('register.submit')));
      await t.tap(find.byKey(const Key('register.submit')));
      await t.pumpAndSettle();
      expect(find.textContaining('only for adults aged 18'), findsOneWidget);
      expect(repo.registrations, isEmpty);
    });

    testWidgets('server refusal is shown with its safe message', (t) async {
      final repo = FakeAuthRepository()
        ..registerFailure = const AppFailure(
          code: 'RATE_LIMITED',
          message: 'Too many attempts. Please wait and try again.',
          retryable: true,
        );
      await openRegister(t, repo);
      await fillValid(t);
      await t.ensureVisible(find.byKey(const Key('register.terms')));
      await t.tap(find.byKey(const Key('register.terms')));
      await t.tap(find.byKey(const Key('register.privacy')));
      await t.ensureVisible(find.byKey(const Key('register.submit')));
      await t.tap(find.byKey(const Key('register.submit')));
      await t.pumpAndSettle();
      expect(find.text('Too many attempts. Please wait and try again.'), findsOneWidget);
    });

    testWidgets('registration switch off shows a paused state, not a form', (t) async {
      final repo = FakeAuthRepository(registrationOpen: false);
      await openRegister(t, repo);
      expect(find.textContaining('New registrations are paused'), findsOneWidget);
      expect(find.byKey(const Key('register.submit')), findsNothing);
    });
  });

  group('accessibility: small screen and 200 % text', () {
    for (final scale in [1.0, 2.0]) {
      testWidgets('welcome and register render without overflow at ${scale}x', (t) async {
        await setSmallPhone(t, textScale: scale);
        await t.pumpWidget(app(FakeAuthRepository()));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await t.ensureVisible(find.text('Get started'));
        await t.tap(find.text('Get started'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        expect(find.byType(RegisterScreen), findsOneWidget);
      });
    }

    testWidgets('primary actions meet the 48 px touch target', (t) async {
      await t.pumpWidget(app(FakeAuthRepository()));
      await t.pumpAndSettle();
      await expectLater(t, meetsGuideline(androidTapTargetGuideline));
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(t, meetsGuideline(textContrastGuideline));
    });
  });
}
