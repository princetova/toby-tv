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
import 'package:toby_tv/features/auth/presentation/sign_in_email_screen.dart';
import 'package:toby_tv/features/auth/presentation/sign_in_password_screen.dart';
import 'package:toby_tv/features/auth/presentation/verify_email_screen.dart';

void main() {
  const cases = [
    _ViewportCase('iPhone reference', Size(393, 852), 1),
    _ViewportCase('small phone', Size(320, 568), 1),
    _ViewportCase('tall phone', Size(412, 915), 1),
    _ViewportCase('wide Chrome', Size(1280, 900), 1),
    _ViewportCase('200 percent text', Size(393, 852), 2),
  ];

  for (final viewport in cases) {
    testWidgets('${viewport.name} keeps every auth screen usable', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = viewport.size;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      final screens = <Widget>[
        AccountDetailsScreen(
          draft: const CreateAccountDraft(),
          onBack: (_) {},
          onContinue: (_) {},
        ),
        FinishSignUpScreen(
          draft: CreateAccountDraft(
            firstName: 'A very long first name that remains readable',
            lastName: 'A very long last name that remains readable',
            birthday: DateTime(1995, 2, 18),
            email: 'a-very-long-viewer-address-that-cannot-fit@example.com',
          ),
          onBack: (_) {},
          onVerificationRequired: (_) {},
        ),
        SignInEmailScreen(
          onBack: () {},
          onContinue: (_) {},
          onCreateAccount: () {},
        ),
        SignInPasswordScreen(
          email: 'viewer@example.com',
          onSignedIn: () {},
          onChangeEmail: () {},
          onForgotPassword: () {},
        ),
        VerifyEmailScreen(
          email: 'viewer@example.com',
          onVerified: () {},
          onChangeEmail: () {},
        ),
        NotificationInvitationScreen(onBack: () {}, onContinue: () {}),
        ProfileEducationScreen(onContinue: () {}),
        ForgotPasswordScreen(onBack: () {}, onCodeRequested: (_) {}),
        RecoveryCodeScreen(
          email: 'a-very-long-viewer-address-that-cannot-fit@example.com',
          onBack: () {},
          onChangeEmail: () {},
          onVerified: (_) {},
        ),
        CreateNewPasswordScreen(onBack: () {}, onPasswordChanged: () {}),
        PasswordChangedScreen(onBackToSignIn: () {}),
      ];

      for (final screen in screens) {
        await tester.pumpWidget(
          _harness(screen, textScale: viewport.textScale),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);

        final scrollable = find.byType(SingleChildScrollView);
        expect(scrollable, findsOneWidget);
        await tester.drag(scrollable, const Offset(0, -240));
        await tester.pump();
        expect(tester.takeException(), isNull);
      }
    });
  }
}

Widget _harness(Widget child, {required double textScale}) {
  return ProviderScope(
    overrides: [
      authControllerProvider.overrideWith(_ResponsiveAuthController.new),
    ],
    child: MaterialApp(
      theme: AppTheme.dark,
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child,
        ),
      ),
    ),
  );
}

class _ResponsiveAuthController extends AuthController {
  @override
  Future<AuthState> build() async => const AuthState.unauthenticated();
}

class _ViewportCase {
  const _ViewportCase(this.name, this.size, this.textScale);

  final String name;
  final Size size;
  final double textScale;
}
