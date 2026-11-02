import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/design_system/components/branding/toby_wordmark.dart';
import 'package:toby_tv/design_system/components/buttons/toby_primary_button.dart';
import 'package:toby_tv/features/auth/application/auth_controller.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';
import 'package:toby_tv/features/auth/presentation/sign_in_email_screen.dart';
import 'package:toby_tv/features/auth/presentation/sign_in_password_screen.dart';
import 'package:toby_tv/features/auth/presentation/verify_email_screen.dart';

void main() {
  testWidgets('verification uses the Firebase email-link flow', (tester) async {
    final controller = _FakeAuthController();
    var verified = false;
    await tester.pumpWidget(
      _harness(
        controller,
        VerifyEmailScreen(
          email: 'viewer@example.com',
          onVerified: () => verified = true,
          onChangeEmail: () {},
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Check your email'), findsOneWidget);
    expect(find.text('viewer@example.com'), findsOneWidget);
    expect(find.text("I've verified my email"), findsOneWidget);
    expect(find.text('Resend verification email'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);

    await tester.tap(find.text("I've verified my email"));
    await tester.pump();
    expect(controller.checkedVerification, isTrue);
    expect(verified, isTrue);
  });

  testWidgets('verification keeps check and resend loading states separate', (
    tester,
  ) async {
    final controller = _PendingVerificationController();
    await tester.pumpWidget(
      _harness(
        controller,
        VerifyEmailScreen(
          email: 'viewer@example.com',
          onVerified: () {},
          onChangeEmail: () {},
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text("I've verified my email"));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Sending...'), findsNothing);
    controller.checkResult.complete(false);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Resend verification email'));
    await tester.pump();
    expect(find.text('Sending...'), findsOneWidget);
    controller.resendResult.complete(false);
    await tester.pumpAndSettle();
  });

  testWidgets('Sign In Email retains approved copy and treatment', (
    tester,
  ) async {
    final controller = _FakeAuthController();
    String? continuedEmail;
    await tester.pumpWidget(
      _harness(
        controller,
        SignInEmailScreen(
          onBack: () {},
          onContinue: (email) => continuedEmail = email,
          onCreateAccount: () {},
        ),
      ),
    );

    expect(find.text('Enter your email to sign in'), findsOneWidget);
    expect(find.textContaining('mobile number'), findsNothing);
    expect(tester.widget<TobyMonogram>(find.byType(TobyMonogram)).size, 54);
    expect(
      tester
          .widget<TobyPrimaryButton>(
            find.widgetWithText(TobyPrimaryButton, 'Continue'),
          )
          .treatment,
      TobyPrimaryButtonTreatment.flat,
    );
    await _enter(tester, 'sign-in-email', 'Viewer@Example.com');
    await tester.tap(find.text('Continue'));
    expect(continuedEmail, 'viewer@example.com');
  });

  testWidgets('Sign In Email rejects an invalid address', (tester) async {
    final controller = _FakeAuthController();
    String? continuedEmail;
    await tester.pumpWidget(
      _harness(
        controller,
        SignInEmailScreen(
          onBack: () {},
          onContinue: (email) => continuedEmail = email,
          onCreateAccount: () {},
        ),
      ),
    );

    await _enter(tester, 'sign-in-email', 'not-an-email');
    await tester.tap(find.text('Continue'));
    await tester.pump();

    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(continuedEmail, isNull);
  });

  testWidgets('Sign In Password uses Firebase login and visibility control', (
    tester,
  ) async {
    final controller = _FakeAuthController();
    var signedIn = false;
    await tester.pumpWidget(
      _harness(
        controller,
        SignInPasswordScreen(
          email: 'viewer@example.com',
          onSignedIn: () => signedIn = true,
          onVerificationRequired: (_) {},
          onAccountSetupRequired: (_) {},
          onChangeEmail: () {},
          onForgotPassword: () {},
        ),
      ),
    );
    await tester.pump();

    final passwordField = find.descendant(
      of: find.byKey(const ValueKey('sign-in-password')),
      matching: find.byType(EditableText),
    );
    expect(tester.widget<EditableText>(passwordField).obscureText, isTrue);
    await tester.tap(find.byTooltip('Show password'));
    await tester.pump();
    expect(tester.widget<EditableText>(passwordField).obscureText, isFalse);

    await _enter(tester, 'sign-in-password', 'a long memorable passphrase');
    await tester.tap(find.text('Sign In'));
    await tester.pump();
    expect(controller.loginEmail, 'viewer@example.com');
    expect(signedIn, isTrue);
  });

  testWidgets('Sign In Password requires a password before submitting', (
    tester,
  ) async {
    final controller = _FakeAuthController();
    await tester.pumpWidget(
      _harness(
        controller,
        SignInPasswordScreen(
          email: 'viewer@example.com',
          onSignedIn: () {},
          onVerificationRequired: (_) {},
          onAccountSetupRequired: (_) {},
          onChangeEmail: () {},
          onForgotPassword: () {},
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Sign In'));
    await tester.pump();

    expect(find.text('Enter your password.'), findsOneWidget);
    expect(controller.loginEmail, isNull);
  });

  testWidgets(
    'Sign In Password blocks duplicate submits and recovers from failure',
    (tester) async {
      final controller = _ControlledLoginController();
      await tester.pumpWidget(
        _harness(
          controller,
          SignInPasswordScreen(
            email: 'viewer@example.com',
            onSignedIn: () {},
            onVerificationRequired: (_) {},
            onAccountSetupRequired: (_) {},
            onChangeEmail: () {},
            onForgotPassword: () {},
          ),
        ),
      );
      await tester.pump();
      await _enter(tester, 'sign-in-password', 'a long memorable passphrase');

      await tester.tap(find.text('Sign In'));
      await tester.tap(find.text('Sign In'));
      await tester.pump();

      expect(controller.loginRequests, 1);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );

      controller.completeWithConnectionFailure();
      await tester.pumpAndSettle();

      expect(
        find.text('TOBY TV could not be reached. Try again shortly.'),
        findsOneWidget,
      );
      expect(find.text('Sign In'), findsOneWidget);
    },
  );
}

Widget _harness(AuthController controller, Widget child) => ProviderScope(
  overrides: [authControllerProvider.overrideWith(() => controller)],
  child: MaterialApp(theme: AppTheme.dark, home: child),
);

Future<void> _enter(WidgetTester tester, String fieldKey, String value) async {
  final field = find.descendant(
    of: find.byKey(ValueKey(fieldKey)),
    matching: find.byType(EditableText),
  );
  await tester.ensureVisible(field);
  await tester.enterText(field, value);
}

class _FakeAuthController extends AuthController {
  bool checkedVerification = false;
  String? loginEmail;

  @override
  Future<AuthState> build() async => const AuthState.unauthenticated();

  @override
  Future<bool> checkEmailVerification() async {
    checkedVerification = true;
    state = const AsyncData(
      AuthState.authenticated(
        AuthUser(
          id: 'user-1',
          displayName: 'Toby Viewer',
          email: 'viewer@example.com',
        ),
      ),
    );
    return true;
  }

  @override
  Future<LoginOutcome> login({
    required String email,
    required String password,
    int? contextId,
  }) async {
    loginEmail = email;
    return LoginOutcome.authenticated;
  }

  @override
  Future<bool> resendVerification() async => true;
}

class _PendingVerificationController extends _FakeAuthController {
  final checkResult = Completer<bool>();
  final resendResult = Completer<bool>();

  @override
  Future<bool> checkEmailVerification() => checkResult.future;

  @override
  Future<bool> resendVerification() => resendResult.future;
}

class _ControlledLoginController extends _FakeAuthController {
  final _result = Completer<LoginOutcome>();
  var loginRequests = 0;
  Object? visibleError;

  @override
  Future<LoginOutcome> login({
    required String email,
    required String password,
    int? contextId,
  }) async {
    loginRequests++;
    final outcome = await _result.future;
    if (outcome == LoginOutcome.failed) {
      visibleError = const AuthApiException(
        code: 'SERVICE_UNAVAILABLE',
        message: 'TOBY TV could not be reached. Try again shortly.',
      );
      state = AsyncError(visibleError!, StackTrace.current);
    }
    return outcome;
  }

  @override
  Object? signInErrorFor(String email, int contextId) => visibleError;

  void completeWithConnectionFailure() => _result.complete(LoginOutcome.failed);
}
