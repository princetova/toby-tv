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
import 'package:toby_tv/features/auth/presentation/password_recovery_service.dart';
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

  testWidgets('production recovery does not pretend a code was sent', (
    tester,
  ) async {
    await tester.pumpWidget(
      _harness(PasswordRecoveryFlow(onBackToSignIn: () {})),
    );
    await _enter(tester, 'recovery-email', 'viewer@example.com');
    await tester.tap(find.text('Continue'));
    await tester.pump();

    expect(
      find.text('Password recovery is not available yet.'),
      findsOneWidget,
    );
    expect(find.text('Enter the code we sent to your email'), findsNothing);
  });

  testWidgets('injected recovery callbacks drive the complete UI flow', (
    tester,
  ) async {
    final service = _FakeRecoveryService();
    var returnedToSignIn = false;
    await tester.pumpWidget(
      _harness(
        PasswordRecoveryFlow(
          service: service,
          onBackToSignIn: () => returnedToSignIn = true,
        ),
      ),
    );

    await _enter(tester, 'recovery-email', 'Viewer@Example.com');
    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(service.requestedEmail, 'viewer@example.com');
    expect(find.text('Enter the code we sent to your email'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('verification-code-input')),
      '123456',
    );
    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(service.verifiedCode, '123456');
    expect(find.text('Create a new password'), findsOneWidget);

    await _enter(
      tester,
      'recovery-new-password',
      'a long memorable passphrase',
    );
    await _enter(
      tester,
      'recovery-confirm-password',
      'a long memorable passphrase',
    );
    await tester.tap(find.text('Change password'));
    await tester.pump();
    expect(service.resetPasswordValue, 'a long memorable passphrase');
    expect(find.text('Password changed'), findsOneWidget);

    await tester.tap(find.text('Back to sign in'));
    expect(returnedToSignIn, isTrue);
  });

  testWidgets('recovery displays expired-code errors inline', (tester) async {
    await tester.pumpWidget(
      _harness(
        RecoveryCodeScreen(
          email: 'viewer@example.com',
          onBack: () {},
          onChangeEmail: () {},
          onVerifyCode: (_) async =>
              throw const PasswordRecoveryPresentationException(
                'That code is invalid or has expired.',
              ),
          onVerified: (_) {},
        ),
      ),
    );
    await tester.enterText(
      find.byKey(const ValueKey('verification-code-input')),
      '123456',
    );
    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(find.text('That code is invalid or has expired.'), findsOneWidget);
  });

  testWidgets('recovery resend exposes and completes its cooldown', (
    tester,
  ) async {
    var resendCount = 0;
    await tester.pumpWidget(
      _harness(
        RecoveryCodeScreen(
          email: 'viewer@example.com',
          onBack: () {},
          onChangeEmail: () {},
          onResend: () async => resendCount += 1,
          onVerified: (_) {},
          resendCooldown: const Duration(seconds: 1),
        ),
      ),
    );
    await tester.tap(find.text('Resend code'));
    await tester.pump();
    expect(resendCount, 1);
    expect(find.text('Resend code in 1s'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Resend code'), findsOneWidget);
  });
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
    state = AsyncData(
      AuthState.awaitingVerification(email: email, maskedDestination: email),
    );
    return true;
  }
}

class _FakeRecoveryService implements PasswordRecoveryService {
  String? requestedEmail;
  String? verifiedCode;
  String? resetPasswordValue;

  @override
  Future<void> requestCode(String email) async => requestedEmail = email;

  @override
  Future<void> verifyCode({required String email, required String code}) async {
    verifiedCode = code;
  }

  @override
  Future<void> resendCode(String email) async {}

  @override
  Future<void> resetPassword({
    required String email,
    required String code,
    required String password,
  }) async {
    resetPasswordValue = password;
  }
}
