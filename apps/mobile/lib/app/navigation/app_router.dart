import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/application/auth_controller.dart';
import '../../features/auth/application/create_account_draft_controller.dart';
import '../../features/auth/domain/auth_models.dart';
import '../../features/auth/presentation/account_details_screen.dart';
import '../../features/auth/presentation/auth_reconnecting_screen.dart';
import '../../features/auth/presentation/finish_sign_up_screen.dart';
import '../../features/auth/presentation/notification_invitation_screen.dart';
import '../../features/auth/presentation/password_recovery_flow.dart';
import '../../features/auth/presentation/profile_education_screen.dart';
import '../../features/auth/presentation/sign_in_email_screen.dart';
import '../../features/auth/presentation/sign_in_password_screen.dart';
import '../../features/auth/presentation/verify_email_screen.dart';
import '../../features/foundation/presentation/foundation_screen.dart';
import '../../features/onboarding/presentation/onboarding_screen.dart';
import '../../features/notifications/application/push_notification_coordinator.dart';
import '../../features/splash/presentation/splash_screen.dart';

abstract final class AppRoutes {
  static const splashName = 'splash';
  static const splashPath = '/splash';
  static const onboardingName = 'onboarding';
  static const onboardingPath = '/onboarding';
  static const createAccountName = 'create-account';
  static const createAccountPath = '/auth/create-account';
  static const finishSignUpName = 'finish-sign-up';
  static const finishSignUpPath = '/auth/create-account/finish';
  static const verifyEmailName = 'verify-email';
  static const verifyEmailPath = '/auth/verify-email';
  static const signInEmailName = 'sign-in-email';
  static const signInEmailPath = '/auth/sign-in';
  static const signInPasswordName = 'sign-in-password';
  static const signInPasswordPath = '/auth/sign-in/password';
  static const passwordRecoveryName = 'password-recovery';
  static const passwordRecoveryPath = '/auth/recovery';
  static const reconnectingName = 'auth-reconnecting';
  static const reconnectingPath = '/auth/reconnecting';
  static const notificationInvitationName = 'notification-invitation';
  static const notificationInvitationPath = '/welcome/notifications';
  static const profileEducationName = 'profile-education';
  static const profileEducationPath = '/welcome/profile';
  static const foundationName = 'foundation';
  static const foundationPath = '/foundation';
}

const _resumeAfterAuthenticationQuery = 'resumeAfterAuthentication';

final appRouterProvider = Provider<GoRouter>((ref) {
  final refresh = _RouterRefreshNotifier();
  ref.listen<AsyncValue<AuthState>>(
    authControllerProvider,
    (_, _) => refresh.notify(),
  );

  final router = GoRouter(
    initialLocation: AppRoutes.splashPath,
    refreshListenable: refresh,
    redirect: (context, state) {
      final snapshot = ref.read(authControllerProvider);
      final path = state.uri.path;
      if (snapshot.isLoading) {
        if (path == AppRoutes.foundationPath) {
          return Uri(
            path: AppRoutes.splashPath,
            queryParameters: const {
              _resumeAfterAuthenticationQuery: AppRoutes.foundationName,
            },
          ).toString();
        }
        return null;
      }
      final authState = switch (snapshot) {
        AsyncData(:final value) => value,
        _ => const AuthState.unauthenticated(),
      };
      if (authState.isReconnecting &&
          path != AppRoutes.splashPath &&
          path != AppRoutes.reconnectingPath) {
        return AppRoutes.reconnectingPath;
      }
      if (path == AppRoutes.reconnectingPath) {
        if (authState.isAuthenticated) return AppRoutes.foundationPath;
        if (!authState.isReconnecting) return AppRoutes.onboardingPath;
      }
      if (path == AppRoutes.splashPath &&
          state.uri.queryParameters[_resumeAfterAuthenticationQuery] ==
              AppRoutes.foundationName) {
        return authState.isAuthenticated
            ? AppRoutes.foundationPath
            : authState.isReconnecting
            ? AppRoutes.reconnectingPath
            : AppRoutes.onboardingPath;
      }
      final isAuthenticationPath =
          path.startsWith('/auth/') || path == AppRoutes.onboardingPath;
      final isCompletingRegistration =
          path == AppRoutes.verifyEmailPath &&
          ref.read(createAccountDraftProvider).registrationSubmitted;
      if (authState.isAuthenticated &&
          isAuthenticationPath &&
          !isCompletingRegistration) {
        return AppRoutes.foundationPath;
      }
      final isPostRegistrationPath =
          path == AppRoutes.notificationInvitationPath ||
          path == AppRoutes.profileEducationPath;
      if (!authState.isAuthenticated &&
          (path == AppRoutes.foundationPath || isPostRegistrationPath)) {
        return AppRoutes.onboardingPath;
      }
      return null;
    },
    routes: [
      GoRoute(
        name: AppRoutes.splashName,
        path: AppRoutes.splashPath,
        builder: (context, state) => SplashScreen(
          onCompleted: () {
            final snapshot = ref.read(authControllerProvider);
            final destination = switch (snapshot) {
              AsyncData(:final value) when value.isAuthenticated =>
                AppRoutes.foundationName,
              AsyncData(:final value) when value.isReconnecting =>
                AppRoutes.reconnectingName,
              _ => AppRoutes.onboardingName,
            };
            context.goNamed(destination);
          },
        ),
      ),
      GoRoute(
        name: AppRoutes.reconnectingName,
        path: AppRoutes.reconnectingPath,
        builder: (context, state) => const AuthReconnectingScreen(),
      ),
      GoRoute(
        name: AppRoutes.onboardingName,
        path: AppRoutes.onboardingPath,
        builder: (context, state) => OnboardingScreen(
          onSignIn: () => context.goNamed(AppRoutes.signInEmailName),
          onGetStarted: () => context.goNamed(AppRoutes.createAccountName),
        ),
      ),
      GoRoute(
        name: AppRoutes.createAccountName,
        path: AppRoutes.createAccountPath,
        builder: (context, state) {
          final draft = ref.read(createAccountDraftProvider);
          return AccountDetailsScreen(
            draft: draft,
            lockEmail: draft.completingAuthenticatedSetup,
            onBack: (updatedDraft) {
              if (updatedDraft.completingAuthenticatedSetup) {
                ref.read(createAccountDraftProvider.notifier).reset();
                unawaited(
                  ref
                      .read(authControllerProvider.notifier)
                      .abandonAccountSetup(),
                );
                context.goNamed(AppRoutes.signInEmailName);
                return;
              }
              ref
                  .read(createAccountDraftProvider.notifier)
                  .saveDraft(updatedDraft);
              context.goNamed(AppRoutes.onboardingName);
            },
            onContinue: (updatedDraft) {
              ref
                  .read(createAccountDraftProvider.notifier)
                  .saveDraft(updatedDraft);
              context.goNamed(AppRoutes.finishSignUpName);
            },
          );
        },
      ),
      GoRoute(
        name: AppRoutes.finishSignUpName,
        path: AppRoutes.finishSignUpPath,
        redirect: (context, state) =>
            ref.read(createAccountDraftProvider).hasAccountDetails
            ? null
            : AppRoutes.createAccountPath,
        builder: (context, state) => FinishSignUpScreen(
          draft: ref.read(createAccountDraftProvider),
          onBack: (draft) {
            ref.read(createAccountDraftProvider.notifier).saveDraft(draft);
            context.goNamed(AppRoutes.createAccountName);
          },
          onVerificationRequired: (email) {
            ref
                .read(createAccountDraftProvider.notifier)
                .markRegistrationSubmitted();
            context.goNamed(AppRoutes.verifyEmailName, extra: email);
          },
          onAccountSetupCompleted: () {
            ref.read(createAccountDraftProvider.notifier).reset();
            context.goNamed(AppRoutes.foundationName);
          },
          onMarketingPreferenceChanged: ref
              .read(createAccountDraftProvider.notifier)
              .saveMarketingPreference,
        ),
      ),
      GoRoute(
        name: AppRoutes.verifyEmailName,
        path: AppRoutes.verifyEmailPath,
        redirect: (context, state) {
          final pendingEmail = switch (ref.read(authControllerProvider)) {
            AsyncData(:final value) => value.pendingEmail,
            _ => null,
          };
          final email = state.extra as String? ?? pendingEmail;
          return email == null || email.isEmpty
              ? AppRoutes.createAccountPath
              : null;
        },
        builder: (context, state) {
          final email =
              state.extra as String? ??
              switch (ref.read(authControllerProvider)) {
                AsyncData(:final value) => value.pendingEmail ?? '',
                _ => '',
              };
          return VerifyEmailScreen(
            email: email,
            onVerified: () =>
                context.goNamed(AppRoutes.notificationInvitationName),
            onChangeEmail: () => context.goNamed(AppRoutes.finishSignUpName),
          );
        },
      ),
      GoRoute(
        name: AppRoutes.signInEmailName,
        path: AppRoutes.signInEmailPath,
        builder: (context, state) => SignInEmailScreen(
          onBack: () => context.goNamed(AppRoutes.onboardingName),
          onContinue: (email) =>
              context.goNamed(AppRoutes.signInPasswordName, extra: email),
          onCreateAccount: () => context.goNamed(AppRoutes.createAccountName),
        ),
      ),
      GoRoute(
        name: AppRoutes.signInPasswordName,
        path: AppRoutes.signInPasswordPath,
        redirect: (context, state) {
          final email = state.extra as String?;
          return email == null || email.isEmpty
              ? AppRoutes.signInEmailPath
              : null;
        },
        builder: (context, state) => SignInPasswordScreen(
          email: state.extra as String? ?? '',
          onSignedIn: () => context.goNamed(AppRoutes.foundationName),
          onVerificationRequired: (email) =>
              context.goNamed(AppRoutes.verifyEmailName, extra: email),
          onAccountSetupRequired: (email) {
            ref
                .read(createAccountDraftProvider.notifier)
                .startAuthenticatedSetup(email);
            context.goNamed(AppRoutes.createAccountName);
          },
          onChangeEmail: () => context.goNamed(AppRoutes.signInEmailName),
          onForgotPassword: () =>
              context.goNamed(AppRoutes.passwordRecoveryName),
        ),
      ),
      GoRoute(
        name: AppRoutes.passwordRecoveryName,
        path: AppRoutes.passwordRecoveryPath,
        builder: (context, state) => PasswordRecoveryFlow(
          onBackToSignIn: () => context.goNamed(AppRoutes.signInEmailName),
        ),
      ),
      GoRoute(
        name: AppRoutes.notificationInvitationName,
        path: AppRoutes.notificationInvitationPath,
        builder: (context, state) => NotificationInvitationScreen(
          onBack: () => context.goNamed(
            AppRoutes.verifyEmailName,
            extra: ref.read(createAccountDraftProvider).email,
          ),
          onContinue: () => context.goNamed(AppRoutes.profileEducationName),
          onRequestPermission: () async {
            await ref
                .read(pushNotificationManagerProvider)
                .enableCurrentSession();
          },
        ),
      ),
      GoRoute(
        name: AppRoutes.profileEducationName,
        path: AppRoutes.profileEducationPath,
        builder: (context, state) => ProfileEducationScreen(
          onContinue: () {
            ref.read(createAccountDraftProvider.notifier).reset();
            context.goNamed(AppRoutes.foundationName);
          },
        ),
      ),
      GoRoute(
        name: AppRoutes.foundationName,
        path: AppRoutes.foundationPath,
        builder: (context, state) {
          final authState = switch (ref.read(authControllerProvider)) {
            AsyncData(:final value) => value,
            _ => throw StateError(
              'The protected route built before authentication completed.',
            ),
          };
          final user = authState.user;
          if (!authState.isAuthenticated || user == null) {
            throw StateError(
              'The protected route built without an authenticated user.',
            );
          }
          return FoundationScreen(
            key: ValueKey('foundation-${authState.firebaseUid ?? user.id}'),
            user: user,
            onSignOut: () {
              unawaited(ref.read(authControllerProvider.notifier).signOut());
            },
          );
        },
      ),
    ],
  );

  ref.onDispose(() {
    router.dispose();
    refresh.dispose();
  });
  return router;
});

class _RouterRefreshNotifier extends ChangeNotifier {
  void notify() => notifyListeners();
}
