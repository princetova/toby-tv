import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/auth/application/auth_controller.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';
import 'package:toby_tv/features/auth/domain/create_account_draft.dart';
import 'package:toby_tv/features/auth/presentation/account_details_screen.dart';
import 'package:toby_tv/features/auth/presentation/finish_sign_up_screen.dart';
import 'package:toby_tv/features/auth/presentation/notification_invitation_screen.dart';
import 'package:toby_tv/features/auth/presentation/password_recovery_flow.dart';
import 'package:toby_tv/features/auth/presentation/profile_education_screen.dart';

final _completedDraft = CreateAccountDraft(
  firstName: 'Toby',
  lastName: 'Viewer',
  birthday: DateTime(1995, 2, 18),
  email: 'viewer@example.com',
);

void main() {
  testWidgets('account details validates required fields and returns a draft', (
    tester,
  ) async {
    CreateAccountDraft? continued;
    await tester.pumpWidget(
      _harness(
        AccountDetailsScreen(
          draft: const CreateAccountDraft(),
          onBack: (_) {},
          datePicker: (_, _) async => DateTime(1995, 2, 18),
          onContinue: (draft) => continued = draft,
        ),
      ),
    );

    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(find.text('Enter your first name.'), findsOneWidget);
    expect(find.text('Enter your last name.'), findsOneWidget);
    expect(find.text('Choose your birthday.'), findsOneWidget);
    expect(find.text('Enter your email address.'), findsOneWidget);

    await _enter(tester, 'account-first-name', 'Toby');
    await _enter(tester, 'account-last-name', 'Viewer');
    final birthdayIcon = find.byIcon(Icons.calendar_month_outlined);
    await tester.ensureVisible(birthdayIcon);
    await tester.pumpAndSettle();
    await tester.tap(birthdayIcon);
    await tester.pump();
    await _enter(tester, 'account-email', 'Viewer@Example.com');
    await tester.ensureVisible(find.text('Continue'));
    await tester.tap(find.text('Continue'));

    expect(continued?.firstName, 'Toby');
    expect(continued?.lastName, 'Viewer');
    expect(continued?.birthday, DateTime(1995, 2, 18));
    expect(continued?.email, 'Viewer@Example.com');
  });

  testWidgets('account details rejects a future birthday', (tester) async {
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    await tester.pumpWidget(
      _harness(
        AccountDetailsScreen(
          draft: const CreateAccountDraft(),
          onBack: (_) {},
          onContinue: (_) {},
          datePicker: (_, _) async => tomorrow,
        ),
      ),
    );

    final birthdayIcon = find.byIcon(Icons.calendar_month_outlined);
    await tester.ensureVisible(birthdayIcon);
    await tester.pumpAndSettle();
    await tester.tap(birthdayIcon);
    await tester.pump();
    await tester.ensureVisible(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(find.text('Birthday cannot be in the future.'), findsOneWidget);
  });

  testWidgets('finish signup submits only the supported registration fields', (
    tester,
  ) async {
    final controller = _RegistrationController();
    String? verificationEmail;
    await tester.pumpWidget(
      _harness(
        FinishSignUpScreen(
          draft: _completedDraft,
          onBack: (_) {},
          onVerificationRequired: (email) => verificationEmail = email,
        ),
        controller: controller,
      ),
    );
    await tester.pump();

    expect(
      tester
          .widget<CheckboxListTile>(
            find.byKey(const ValueKey('finish-marketing')),
          )
          .value,
      isFalse,
    );
    expect(find.textContaining('PulseTrading'), findsNothing);
    expect(find.textContaining('Payments Terms'), findsNothing);
    expect(find.textContaining('travel'), findsNothing);

    await _enter(tester, 'finish-password', 'a long memorable passphrase');
    await _enter(
      tester,
      'finish-confirm-password',
      'a long memorable passphrase',
    );
    await tester.ensureVisible(find.text('Agree and continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Agree and continue'));
    await tester.pump();

    expect(controller.displayName, 'Toby Viewer');
    expect(controller.email, 'viewer@example.com');
    expect(controller.password, 'a long memorable passphrase');
    expect(controller.marketingOptIn, isFalse);
    expect(verificationEmail, 'viewer@example.com');
  });

  testWidgets('finish signup reports short and mismatched passwords', (
    tester,
  ) async {
    await tester.pumpWidget(
      _harness(
        FinishSignUpScreen(
          draft: _completedDraft,
          onBack: (_) {},
          onVerificationRequired: (_) {},
        ),
        controller: _RegistrationController(),
      ),
    );

    await _enter(tester, 'finish-password', 'too short');
    await _enter(
      tester,
      'finish-confirm-password',
      'different but long enough',
    );
    await tester.ensureVisible(find.text('Agree and continue'));
    await tester.tap(find.text('Agree and continue'));
    await tester.pump();

    expect(find.text('Use at least 15 characters.'), findsAtLeastNWidgets(1));
    expect(find.text('Passwords do not match yet.'), findsOneWidget);
  });

  testWidgets('both notification choices continue without an OS package', (
    tester,
  ) async {
    var continued = 0;
    await tester.pumpWidget(
      _harness(
        NotificationInvitationScreen(
          onBack: () {},
          onContinue: () => continued += 1,
        ),
      ),
    );
    await tester.tap(find.text('Turn on notifications'));
    expect(continued, 1);

    await tester.ensureVisible(find.text('Not now'));
    await tester.tap(find.text('Not now'));
    expect(continued, 2);
  });

  testWidgets('notification permission behavior remains injectable', (
    tester,
  ) async {
    var permissionRequests = 0;
    var continued = false;
    await tester.pumpWidget(
      _harness(
        NotificationInvitationScreen(
          onBack: () {},
          onContinue: () => continued = true,
          onRequestPermission: () async => permissionRequests += 1,
        ),
      ),
    );
    await tester.tap(find.text('Turn on notifications'));
    await tester.pump();
    expect(permissionRequests, 1);
    expect(continued, isTrue);
  });

  testWidgets('profile education uses singular copy and approved artwork', (
    tester,
  ) async {
    var continued = false;
    await tester.pumpWidget(
      _harness(ProfileEducationScreen(onContinue: () => continued = true)),
    );

    expect(find.text('HOW YOUR PROFILE WORKS'), findsOneWidget);
    expect(
      find.text(
        'Your profile keeps track of what you watch and where you left off',
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey(ProfileEducationScreen.artworkPath)),
      findsOneWidget,
    );
    await tester.ensureVisible(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    expect(continued, isTrue);
  });

  testWidgets('password recovery sends a real Firebase reset email', (
    tester,
  ) async {
    final controller = _RegistrationController();
    await tester.pumpWidget(
      _harness(
        PasswordRecoveryFlow(onBackToSignIn: () {}),
        controller: controller,
      ),
    );
    await _enter(tester, 'recovery-email', 'Viewer@Example.com');
    await tester.tap(find.text('Send reset email'));
    await tester.pump();

    expect(controller.resetEmail, 'Viewer@Example.com');
    expect(find.text('Check your email'), findsOneWidget);
    expect(find.textContaining('verification code'), findsNothing);
  });

  testWidgets(
    'password recovery blocks duplicate sends and recovers on error',
    (tester) async {
      final controller = _PendingResetController();
      await tester.pumpWidget(
        _harness(
          PasswordRecoveryFlow(onBackToSignIn: () {}),
          controller: controller,
        ),
      );
      await _enter(tester, 'recovery-email', 'viewer@example.com');

      await tester.tap(find.text('Send reset email'));
      await tester.tap(find.text('Send reset email'));
      await tester.pump();

      expect(controller.resetRequests, 1);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      controller.completeWithFailure();
      await tester.pumpAndSettle();

      expect(
        find.text('Password reset could not be started. Try again.'),
        findsOneWidget,
      );
      expect(find.text('Send reset email'), findsOneWidget);
    },
  );
}

Widget _harness(Widget child, {AuthController? controller}) {
  return ProviderScope(
    overrides: [
      authControllerProvider.overrideWith(
        () => controller ?? _RegistrationController(),
      ),
    ],
    child: MaterialApp(theme: AppTheme.dark, home: child),
  );
}

Future<void> _enter(WidgetTester tester, String key, String value) async {
  final field = find.descendant(
    of: find.byKey(ValueKey(key)),
    matching: find.byType(EditableText),
  );
  await tester.ensureVisible(field);
  await tester.enterText(field, value);
}

class _RegistrationController extends AuthController {
  String? displayName;
  String? email;
  String? password;
  bool? marketingOptIn;
  String? resetEmail;

  @override
  Future<AuthState> build() async => const AuthState.unauthenticated();

  @override
  Future<bool> register({
    required String displayName,
    required String email,
    required String password,
    required bool marketingOptIn,
  }) async {
    this.displayName = displayName;
    this.email = email;
    this.password = password;
    this.marketingOptIn = marketingOptIn;
    state = AsyncData(AuthState.awaitingVerification(email: email));
    return true;
  }

  @override
  Future<bool> sendPasswordResetEmail(String email) async {
    resetEmail = email;
    return true;
  }
}

class _PendingResetController extends _RegistrationController {
  final _result = Completer<bool>();
  var resetRequests = 0;

  @override
  Future<bool> sendPasswordResetEmail(String email) async {
    resetRequests++;
    resetEmail = email;
    final sent = await _result.future;
    if (!sent) {
      state = AsyncError(
        const AuthApiException(
          code: 'NETWORK_ERROR',
          message: 'Password reset could not be started. Try again.',
        ),
        StackTrace.current,
      );
    }
    return sent;
  }

  void completeWithFailure() => _result.complete(false);
}
