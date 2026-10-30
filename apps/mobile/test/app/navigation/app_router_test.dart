import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/app.dart';
import 'package:toby_tv/app/navigation/app_router.dart';
import 'package:toby_tv/features/auth/application/auth_controller.dart';
import 'package:toby_tv/features/auth/application/create_account_draft_controller.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';
import 'package:toby_tv/features/auth/presentation/account_details_screen.dart';
import 'package:toby_tv/features/auth/presentation/auth_reconnecting_screen.dart';
import 'package:toby_tv/features/auth/presentation/finish_sign_up_screen.dart';
import 'package:toby_tv/features/auth/presentation/notification_invitation_screen.dart';
import 'package:toby_tv/features/auth/presentation/profile_education_screen.dart';
import 'package:toby_tv/features/auth/presentation/verify_email_screen.dart';
import 'package:toby_tv/features/catalogue/application/catalogue_controller.dart';
import 'package:toby_tv/features/discovery/application/discovery_controller.dart';
import 'package:toby_tv/features/foundation/presentation/foundation_screen.dart';
import 'package:toby_tv/features/messaging/application/message_controller.dart';
import 'package:toby_tv/features/notifications/application/notification_controller.dart';
import 'package:toby_tv/features/notifications/data/notification_repository.dart';
import 'package:toby_tv/features/notifications/domain/notification_models.dart';
import 'package:toby_tv/features/onboarding/presentation/onboarding_screen.dart';
import 'package:toby_tv/features/profile/application/viewing_profile_controller.dart';
import 'package:toby_tv/features/profile/domain/viewing_profile.dart';
import 'package:toby_tv/features/splash/presentation/splash_screen.dart';

import '../../features/discovery/discovery_test_repository.dart';
import '../../features/messaging/message_test_repository.dart';

const restoredUser = AuthUser(
  id: 'user-1',
  displayName: 'Toby Viewer',
  email: 'viewer@example.com',
);

void main() {
  testWidgets('/foundation cannot render while authentication is loading', (
    tester,
  ) async {
    final controller = _RouterAuthController.pending();
    final container = await _pumpApp(tester, controller);

    container.read(appRouterProvider).go(AppRoutes.foundationPath);
    await tester.pump();

    expect(find.byType(FoundationScreen), findsNothing);
    expect(find.byType(SplashScreen), findsOneWidget);
    expect(
      container.read(appRouterProvider).routeInformationProvider.value.uri.path,
      AppRoutes.splashPath,
    );
  });

  testWidgets('an unauthenticated restoration redirects to onboarding', (
    tester,
  ) async {
    final controller = _RouterAuthController.pending();
    final container = await _pumpApp(tester, controller);

    container.read(appRouterProvider).go(AppRoutes.foundationPath);
    await tester.pump();
    controller.complete(const AuthState.unauthenticated());
    await tester.pumpAndSettle();

    expect(find.byType(FoundationScreen), findsNothing);
    expect(find.byType(OnboardingScreen), findsOneWidget);
  });

  testWidgets('a restored authenticated user reaches /foundation', (
    tester,
  ) async {
    final controller = _RouterAuthController.pending();
    final container = await _pumpApp(tester, controller);

    container.read(appRouterProvider).go(AppRoutes.foundationPath);
    await tester.pump();
    controller.complete(const AuthState.authenticated(restoredUser));
    await tester.pump();
    await tester.pump();

    expect(find.byType(FoundationScreen), findsOneWidget);
    expect(
      find.byKey(const ValueKey('profile-entry-cinematic-layout')),
      findsOneWidget,
    );
    expect(find.text('Who’s watching?'), findsNothing);
    expect(find.byType(ProfileEducationScreen), findsNothing);
  });

  testWidgets('backend timeout keeps restored Firebase user off credentials', (
    tester,
  ) async {
    final controller = _RouterAuthController.reconnecting();
    final container = await _pumpApp(tester, controller);

    container.read(appRouterProvider).go(AppRoutes.foundationPath);
    await tester.pumpAndSettle();

    expect(find.byType(AuthReconnectingScreen), findsOneWidget);
    expect(find.text('Connecting to TOBY TV'), findsOneWidget);
    expect(find.text('Enter your password'), findsNothing);
    expect(
      container.read(appRouterProvider).routeInformationProvider.value.uri.path,
      AppRoutes.reconnectingPath,
    );
  });

  testWidgets('returning sign-in routes directly to profile entry', (
    tester,
  ) async {
    final controller = _RouterAuthController.unauthenticated();
    final container = await _pumpApp(tester, controller);
    await container.read(authControllerProvider.future);

    container
        .read(appRouterProvider)
        .goNamed(AppRoutes.signInPasswordName, extra: 'viewer@example.com');
    await tester.pumpAndSettle();
    controller.authenticate();
    await tester.pumpAndSettle();

    expect(find.byType(FoundationScreen), findsOneWidget);
    expect(
      find.byKey(const ValueKey('profile-entry-cinematic-layout')),
      findsOneWidget,
    );
    expect(find.byType(ProfileEducationScreen), findsNothing);
    expect(find.byType(NotificationInvitationScreen), findsNothing);
  });

  testWidgets('signing out returns to onboarding', (tester) async {
    final controller = _RouterAuthController.authenticated();
    final container = await _pumpApp(tester, controller);
    await container.read(authControllerProvider.future);
    await tester.pump();

    container.read(appRouterProvider).go(AppRoutes.foundationPath);
    await tester.pumpAndSettle();
    expect(find.byType(FoundationScreen), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('profile-entry-tile')));
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Sign Out'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign Out'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 2));
    await tester.pumpAndSettle();
    expect(find.byType(FoundationScreen), findsNothing);
    expect(find.byType(OnboardingScreen), findsOneWidget);
  });

  testWidgets('registration continues through verification and education', (
    tester,
  ) async {
    final controller = _RouterAuthController.unauthenticated();
    final container = await _pumpApp(tester, controller);
    await container.read(authControllerProvider.future);
    container
        .read(createAccountDraftProvider.notifier)
        .saveAccountDetails(
          firstName: 'Toby',
          lastName: 'Viewer',
          birthday: DateTime(1995, 2, 18),
          email: 'viewer@example.com',
        );

    container.read(appRouterProvider).go(AppRoutes.finishSignUpPath);
    await tester.pumpAndSettle();
    expect(find.byType(FinishSignUpScreen), findsOneWidget);

    await _enter(tester, 'finish-password', 'a long memorable passphrase');
    await _enter(
      tester,
      'finish-confirm-password',
      'a long memorable passphrase',
    );
    await tester.ensureVisible(find.text('Agree and continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Agree and continue'));
    await tester.pumpAndSettle();

    expect(find.byType(VerifyEmailScreen), findsOneWidget);
    await tester.tap(find.text("I've verified my email"));
    await tester.pumpAndSettle();

    expect(find.byType(NotificationInvitationScreen), findsOneWidget);
    await tester.ensureVisible(find.text('Not now'));
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(find.byType(ProfileEducationScreen), findsOneWidget);

    await tester.ensureVisible(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.byType(FoundationScreen), findsOneWidget);
    expect(
      container.read(createAccountDraftProvider).hasAccountDetails,
      isFalse,
    );
  });

  testWidgets('back navigation preserves the account creation draft', (
    tester,
  ) async {
    final controller = _RouterAuthController.unauthenticated();
    final container = await _pumpApp(tester, controller);
    await container.read(authControllerProvider.future);
    container
        .read(createAccountDraftProvider.notifier)
        .saveAccountDetails(
          firstName: 'Toby',
          lastName: 'Viewer',
          birthday: DateTime(1995, 2, 18),
          email: 'viewer@example.com',
        );

    container.read(appRouterProvider).go(AppRoutes.finishSignUpPath);
    await tester.pumpAndSettle();
    await _enter(tester, 'finish-email', 'changed@example.com');
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    expect(find.byType(AccountDetailsScreen), findsOneWidget);
    expect(
      container.read(createAccountDraftProvider).email,
      'changed@example.com',
    );
    expect(find.text('changed@example.com'), findsOneWidget);
  });

  testWidgets(
    'marketing preference survives backward and forward navigation without passwords',
    (tester) async {
      final controller = _RouterAuthController.unauthenticated();
      final container = await _pumpApp(tester, controller);
      await container.read(authControllerProvider.future);
      container
          .read(createAccountDraftProvider.notifier)
          .saveAccountDetails(
            firstName: 'Toby',
            lastName: 'Viewer',
            birthday: DateTime(1995, 2, 18),
            email: 'viewer@example.com',
          );

      container.read(appRouterProvider).go(AppRoutes.finishSignUpPath);
      await tester.pumpAndSettle();
      await _enter(tester, 'finish-password', 'a long memorable passphrase');
      await _enter(
        tester,
        'finish-confirm-password',
        'a long memorable passphrase',
      );

      final marketingPreference = find.byKey(
        const ValueKey('finish-marketing'),
      );
      await tester.ensureVisible(marketingPreference);
      await tester.pumpAndSettle();
      await tester.tap(marketingPreference);
      await tester.pump();
      expect(
        tester.widget<CheckboxListTile>(marketingPreference).value,
        isTrue,
      );

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(AccountDetailsScreen), findsOneWidget);
      expect(container.read(createAccountDraftProvider).marketingOptIn, isTrue);

      await tester.ensureVisible(find.text('Continue'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(find.byType(FinishSignUpScreen), findsOneWidget);
      expect(
        tester
            .widget<CheckboxListTile>(
              find.byKey(const ValueKey('finish-marketing')),
            )
            .value,
        isTrue,
      );
      final passwordField = find.descendant(
        of: find.byKey(const ValueKey('finish-password')),
        matching: find.byType(EditableText),
      );
      expect(
        tester.widget<EditableText>(passwordField).controller.text,
        isEmpty,
      );
      final confirmationField = find.descendant(
        of: find.byKey(const ValueKey('finish-confirm-password')),
        matching: find.byType(EditableText),
      );
      expect(
        tester.widget<EditableText>(confirmationField).controller.text,
        isEmpty,
      );

      await _enter(tester, 'finish-password', 'a long memorable passphrase');
      await _enter(
        tester,
        'finish-confirm-password',
        'a long memorable passphrase',
      );
      await tester.ensureVisible(find.text('Agree and continue'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Agree and continue'));
      await tester.pumpAndSettle();
      expect(controller.registeredMarketingOptIn, isTrue);
    },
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

Future<ProviderContainer> _pumpApp(
  WidgetTester tester,
  _RouterAuthController controller,
) async {
  final container = ProviderContainer(
    overrides: [
      authControllerProvider.overrideWith(() => controller),
      viewingProfileControllerProvider.overrideWith(
        _RouterProfileController.new,
      ),
      catalogueControllerProvider.overrideWith(_RouterCatalogueController.new),
      discoveryRepositoryProvider.overrideWithValue(FakeDiscoveryRepository()),
      messageRepositoryProvider.overrideWithValue(FakeMessageRepository()),
      notificationRepositoryProvider.overrideWithValue(
        _RouterNotificationRepository(),
      ),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const TobyTvApp()),
  );
  await tester.pump();
  return container;
}

class _RouterNotificationRepository implements NotificationRepository {
  @override
  Future<NotificationPage> list({String? cursor}) async =>
      const NotificationPage(items: [], nextCursor: null);

  @override
  Future<int> unreadCount() async => 0;

  @override
  Future<void> markRead(String id) async {}

  @override
  Future<void> markAllRead() async {}

  @override
  Future<void> publishAnnouncement(String title, String message) async {}
}

class _RouterCatalogueController extends CatalogueController {
  @override
  Future<CatalogueState> build() async =>
      const CatalogueState(items: [], genres: [], filter: CatalogueFilter());
}

class _RouterProfileController extends ViewingProfileController {
  @override
  Future<ViewingProfile> build() async =>
      const ViewingProfile(id: 'profile-1', name: 'Toby Viewer');
}

class _RouterAuthController extends AuthController {
  _RouterAuthController.pending()
    : _restoration = Completer<AuthState>(),
      _initial = null;

  _RouterAuthController.authenticated()
    : _restoration = null,
      _initial = const AuthState.authenticated(restoredUser);

  _RouterAuthController.unauthenticated()
    : _restoration = null,
      _initial = const AuthState.unauthenticated();

  _RouterAuthController.reconnecting()
    : _restoration = null,
      _initial = const AuthState.reconnecting(
        email: 'viewer@example.com',
        firebaseUid: 'firebase-user-1',
        message: 'TOBY TV is taking longer than usual to respond.',
      );

  final Completer<AuthState>? _restoration;
  final AuthState? _initial;
  bool? registeredMarketingOptIn;

  @override
  Future<AuthState> build() async {
    final initial = _initial;
    if (initial != null) {
      return initial;
    }
    return _restoration!.future;
  }

  void complete(AuthState value) => _restoration!.complete(value);

  void authenticate() {
    state = const AsyncData(AuthState.authenticated(restoredUser));
  }

  @override
  Future<void> signOut() async {
    state = const AsyncLoading();
    await Future<void>.delayed(const Duration(milliseconds: 1));
    state = const AsyncData(AuthState.unauthenticated());
  }

  @override
  Future<bool> register({
    required String displayName,
    required String email,
    required String password,
    required bool marketingOptIn,
  }) async {
    registeredMarketingOptIn = marketingOptIn;
    state = AsyncData(
      AuthState.awaitingVerification(email: email.trim().toLowerCase()),
    );
    return true;
  }

  @override
  Future<bool> checkEmailVerification() async {
    state = const AsyncData(AuthState.authenticated(restoredUser));
    return true;
  }
}
