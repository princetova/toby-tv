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
  testWidgets('Verify Email accepts exactly six digits', (tester) async {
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

    await _enter(tester, 'verify-email-code', '12345');
    await tester.tap(find.text('Verify email'));
    await tester.pump();
    expect(find.text('Enter the six-digit code.'), findsOneWidget);
    expect(verified, isFalse);

    await _enter(tester, 'verify-email-code', '123456');
    await tester.tap(find.text('Verify email'));
    await tester.pump();

    expect(controller.verifiedEmail, 'viewer@example.com');
    expect(controller.verifiedCode, '123456');
    expect(verified, isTrue);
  });

  testWidgets('Sign In Email uses TOBY TV-only copy and continues with email', (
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
    expect(find.textContaining('reCAPTCHA'), findsNothing);
    expect(find.textContaining('Speedmart'), findsNothing);
    expect(tester.widget<TobyWordmark>(find.byType(TobyWordmark)).width, 128);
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

  testWidgets('Sign In Password preserves change and visibility controls', (
    tester,
  ) async {
    final controller = _FakeAuthController();
    var changeRequested = false;
    var recoveryRequested = false;
    await tester.pumpWidget(
      _harness(
        controller,
        SignInPasswordScreen(
          email: 'viewer@example.com',
          onSignedIn: () {},
          onChangeEmail: () => changeRequested = true,
          onForgotPassword: () => recoveryRequested = true,
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Enter your password'), findsOneWidget);
    expect(find.text('viewer@example.com'), findsOneWidget);
    expect(find.text('Forgot password?'), findsOneWidget);
    expect(find.textContaining('code instead'), findsNothing);

    await tester.tap(find.text('Change'));
    expect(changeRequested, isTrue);

    await tester.tap(find.text('Forgot password?'));
    expect(recoveryRequested, isTrue);

    final passwordField = find.descendant(
      of: find.byKey(const ValueKey('sign-in-password')),
      matching: find.byType(EditableText),
    );
    expect(tester.widget<EditableText>(passwordField).obscureText, isTrue);
    await tester.tap(find.byTooltip('Show password'));
    await tester.pump();
    expect(tester.widget<EditableText>(passwordField).obscureText, isFalse);
  });

  testWidgets('verification entry supports six-digit paste and backspace', (
    tester,
  ) async {
    final controller = _FakeAuthController();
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

    expect(find.text('Enter the code we sent to your email'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('verification-code-digit-5')),
      findsOneWidget,
    );
    expect(find.text('viewer@example.com'), findsOneWidget);

    final input = find.byKey(const ValueKey('verification-code-input'));
    final textField = tester.widget<TextField>(input);
    expect(textField.keyboardType, TextInputType.number);
    expect(textField.autofillHints, contains(AutofillHints.oneTimeCode));

    await tester.enterText(input, '123456');
    await tester.pump();
    for (var index = 0; index < 6; index++) {
      expect(
        find.descendant(
          of: find.byKey(ValueKey('verification-code-digit-$index')),
          matching: find.text('${index + 1}'),
        ),
        findsOneWidget,
      );
    }

    await tester.enterText(input, '12345');
    await tester.pump();
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('verification-code-digit-5')),
        matching: find.text('6'),
      ),
      findsNothing,
    );
    expect(
      find.bySemanticsLabel('Six-digit verification code'),
      findsOneWidget,
    );
  });

  testWidgets('Verify Email safely ellipsizes a long complete email', (
    tester,
  ) async {
    final controller = _FakeAuthController();
    const longEmail = 'a-very-long-viewer-address-that-cannot-fit@example.com';
    await tester.pumpWidget(
      _harness(
        controller,
        VerifyEmailScreen(
          email: longEmail,
          onVerified: () {},
          onChangeEmail: () {},
        ),
      ),
    );
    await tester.pump();

    final emailText = tester.widget<Text>(find.text(longEmail));
    expect(emailText.maxLines, 1);
    expect(emailText.softWrap, isFalse);
    expect(emailText.overflow, TextOverflow.ellipsis);
    expect(tester.takeException(), isNull);
  });

  testWidgets('verification and resend show only their own loading state', (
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

    await tester.enterText(
      find.byKey(const ValueKey('verification-code-input')),
      '123456',
    );
    await tester.tap(find.text('Verify email'));
    await tester.pump();

    final primaryButton = find.byKey(const ValueKey('toby-primary-button'));
    expect(
      find.descendant(
        of: primaryButton,
        matching: find.byType(CircularProgressIndicator),
      ),
      findsOneWidget,
    );
    expect(find.text('Resending…'), findsNothing);

    controller.verifyResult.complete(false);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Resend code'));
    await tester.pump();

    expect(find.text('Resending…'), findsOneWidget);
    expect(
      find.descendant(
        of: primaryButton,
        matching: find.byType(CircularProgressIndicator),
      ),
      findsNothing,
    );

    controller.resendResult.complete(false);
    await tester.pumpAndSettle();
  });
}

Widget _harness(_FakeAuthController controller, Widget child) {
  return ProviderScope(
    overrides: [authControllerProvider.overrideWith(() => controller)],
    child: MaterialApp(theme: AppTheme.dark, home: child),
  );
}

Future<void> _enter(WidgetTester tester, String fieldKey, String value) async {
  final field = find.descendant(
    of: find.byKey(ValueKey(fieldKey)),
    matching: find.byType(EditableText),
  );
  await tester.ensureVisible(field);
  await tester.enterText(field, value);
}

class _FakeAuthController extends AuthController {
  String? registeredEmail;
  String? registeredPassword;
  String? verifiedEmail;
  String? verifiedCode;
  String? loginEmail;
  String? loginPassword;

  @override
  Future<AuthState> build() async => const AuthState.unauthenticated();

  @override
  Future<bool> register({
    required String displayName,
    required String email,
    required String password,
    required bool marketingOptIn,
  }) async {
    registeredEmail = email;
    registeredPassword = password;
    state = const AsyncData(
      AuthState.awaitingVerification(
        email: 'viewer@example.com',
        maskedDestination: 'vi••••@example.com',
      ),
    );
    return true;
  }

  @override
  Future<bool> verifyEmail({
    required String email,
    required String code,
  }) async {
    verifiedEmail = email;
    verifiedCode = code;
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
  Future<bool> login({required String email, required String password}) async {
    loginEmail = email;
    loginPassword = password;
    return true;
  }

  @override
  Future<bool> resendVerification(String email) async => true;
}

class _PendingVerificationController extends _FakeAuthController {
  final verifyResult = Completer<bool>();
  final resendResult = Completer<bool>();

  @override
  Future<bool> verifyEmail({required String email, required String code}) =>
      verifyResult.future;

  @override
  Future<bool> resendVerification(String email) => resendResult.future;
}
