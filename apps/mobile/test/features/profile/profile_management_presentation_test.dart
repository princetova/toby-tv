import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';
import 'package:toby_tv/features/profile/application/viewing_profile_controller.dart';
import 'package:toby_tv/features/profile/domain/viewing_profile.dart';
import 'package:toby_tv/features/profile/presentation/account_screen.dart';
import 'package:toby_tv/features/profile/presentation/manage_profile_screen.dart';

const _user = AuthUser(
  id: 'account-id',
  displayName: 'Princetova Toby-Diala',
  email: 'viewer@example.com',
);
const _profile = ViewingProfile(
  id: 'profile-id',
  name: 'Princetova',
  bio: 'Cinema, anime and unforgettable stories.',
);

void main() {
  testWidgets('Manage Profile uses a responsive identity and details layout', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1024, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          viewingProfileControllerProvider.overrideWith(
            _PresentationProfileController.new,
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const ManageProfileScreen(profile: _profile),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final identity = tester.getRect(
      find.byKey(const ValueKey('manage-profile-identity-panel')),
    );
    final details = tester.getRect(
      find.byKey(const ValueKey('manage-profile-details-panel')),
    );
    expect(identity.right, lessThan(details.left));
    expect(find.text('Your space. Your identity.'), findsOneWidget);
    expect(find.text('Public identity'), findsOneWidget);
    expect(find.text('Save profile'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Manage Profile remains scroll-safe at 320px and 200% text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          viewingProfileControllerProvider.overrideWith(
            _PresentationProfileController.new,
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: const ManageProfileScreen(profile: _profile),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('manage-profile-scroll')), findsOneWidget);
    expect(find.byKey(const ValueKey('profile-name-field')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Account presents identity, legal, session and danger hierarchy',
    (tester) async {
      tester.view.physicalSize = const Size(1100, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: AccountScreen(
            user: _user,
            profile: _profile,
            onSignOut: () {},
            onDeleteAccount: () async {},
          ),
        ),
      );
      await tester.pump();

      expect(find.byKey(const ValueKey('account-hero')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('account-identity-section')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('account-legal-section')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('account-session-section')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('account-danger-zone')), findsOneWidget);
      expect(find.text('viewer@example.com'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Account remains usable at 320px and 200% text', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: AccountScreen(
          user: _user,
          profile: _profile,
          onSignOut: () {},
          onDeleteAccount: () async {},
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const ValueKey('account-scroll')), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Sign Out'), 400);
    expect(find.text('Sign Out'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _PresentationProfileController extends ViewingProfileController {
  @override
  Future<ViewingProfile> build() async => _profile;
}
