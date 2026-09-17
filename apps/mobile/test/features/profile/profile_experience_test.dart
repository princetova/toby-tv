import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';
import 'package:toby_tv/features/catalogue/application/catalogue_controller.dart';
import 'package:toby_tv/features/catalogue/domain/catalogue_models.dart';
import 'package:toby_tv/features/catalogue/presentation/catalogue_browse_screen.dart';
import 'package:toby_tv/features/catalogue/presentation/catalogue_home_selector.dart';
import 'package:toby_tv/features/catalogue/presentation/categories_overlay.dart';
import 'package:toby_tv/features/discovery/application/discovery_controller.dart';
import 'package:toby_tv/features/foundation/presentation/foundation_screen.dart';
import 'package:toby_tv/features/profile/application/viewing_profile_controller.dart';
import 'package:toby_tv/features/profile/domain/viewing_profile.dart';
import 'package:toby_tv/features/profile/presentation/account_screen.dart';
import 'package:toby_tv/features/profile/presentation/manage_profile_screen.dart';
import 'package:toby_tv/features/profile/presentation/more_sheet.dart';
import 'package:toby_tv/features/profile/presentation/profile_app_shell.dart';
import 'package:toby_tv/features/profile/presentation/profile_entry_screen.dart';
import 'package:toby_tv/features/profile/presentation/profile_loading_screen.dart';
import 'package:toby_tv/features/profile/presentation/toby_bottom_navigation.dart';

import '../discovery/discovery_test_repository.dart';

const user = AuthUser(
  id: 'user-1',
  displayName: 'Toby Viewer',
  email: 'viewer@example.com',
);
const profile = ViewingProfile(id: 'profile-1', name: 'Toby Viewer');

void main() {
  testWidgets('profile entry transitions into the bottom-navigation shell', (
    tester,
  ) async {
    final controller = _ProfileController();
    await tester.pumpWidget(_harness(controller, onSignOut: () {}));
    await tester.pump();

    expect(find.byType(ProfileEntryScreen), findsOneWidget);
    expect(
      find.byKey(const ValueKey('profile-entry-cinematic-layout')),
      findsOneWidget,
    );
    expect(find.text('Who’s watching?'), findsNothing);
    expect(
      find.byKey(const ValueKey('profile-entry-hero-fallback')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('profile-avatar-initials')),
      findsOneWidget,
    );
    expect(find.text('Toby Viewer'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('profile-entry-tile')));
    await tester.pump();
    expect(find.byType(ProfileLoadingScreen), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.byType(ProfileAppShell), findsOneWidget);
    expect(find.text('Home'), findsWidgets);
    expect(find.text('More'), findsOneWidget);
  });

  testWidgets(
    'profile entry uses safe artwork and saved viewing-profile state',
    (tester) async {
      const savedProfile = ViewingProfile(
        id: 'profile-saved',
        name: 'Amina Viewer',
        avatarKey: 'https://media.example.test/amina-avatar.webp',
      );
      final controller = _StaticProfileController(savedProfile);
      await tester.pumpWidget(
        _harness(
          controller,
          onSignOut: () {},
          catalogueController: _FeaturedCatalogueController(),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('Amina Viewer'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('profile-avatar-image-profile-saved')),
        findsOneWidget,
      );
      expect(
        find.byKey(
          const ValueKey('assets/images/auth/profile_education_cube.png'),
        ),
        findsOneWidget,
      );
      expect(
        tester.getSize(find.byKey(const ValueKey('toby-wordmark'))).width,
        104,
      );
      expect(find.text('Who’s watching?'), findsNothing);
    },
  );

  testWidgets('profile entry is semantic and keyboard activatable', (
    tester,
  ) async {
    final controller = _ProfileController();
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_harness(controller, onSignOut: () {}));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Continue as Toby Viewer'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();

    expect(find.byType(ProfileLoadingScreen), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    expect(find.byType(ProfileAppShell), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('profile selection enters Home exactly once', (tester) async {
    final controller = _ProfileController();
    await tester.pumpWidget(_harness(controller, onSignOut: () {}));
    await tester.pumpAndSettle();
    final tile = tester.widget<InkWell>(
      find.byKey(const ValueKey('profile-entry-tile')),
    );

    tile.onTap!();
    tile.onTap!();
    await tester.pump();
    expect(find.byType(ProfileLoadingScreen), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();

    expect(find.byType(ProfileAppShell), findsOneWidget);
    expect(find.byType(TobyBottomNavigation), findsOneWidget);
  });

  testWidgets(
    'profile selection starts one Home request during the transition',
    (tester) async {
      final gate = Completer<void>();
      final repository = FakeDiscoveryRepository(homeGate: gate);
      final controller = _ProfileController();
      await tester.pumpWidget(
        _harness(controller, onSignOut: () {}, discoveryRepository: repository),
      );
      await tester.pump();

      await tester.tap(find.byKey(const ValueKey('profile-entry-tile')));
      await tester.pump();

      expect(find.byType(ProfileLoadingScreen), findsOneWidget);
      expect(repository.homeCalls, 1);

      await tester.pump(
        profileSelectionTransitionDuration + const Duration(milliseconds: 1),
      );
      expect(find.byType(ProfileAppShell), findsOneWidget);
      expect(repository.homeCalls, 1);

      gate.complete();
      await tester.pumpAndSettle();
      expect(repository.homeCalls, 1);
      expect(
        find.byKey(const ValueKey('discovery-home-scroll')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'profile selection clears stale My List without eagerly loading the tab',
    (tester) async {
      final repository = FakeDiscoveryRepository()
        ..savedIds.add(testDiscoveryMovie.id);
      final container = ProviderContainer(
        overrides: [
          viewingProfileControllerProvider.overrideWith(
            () => _ProfileController(),
          ),
          catalogueControllerProvider.overrideWith(
            () => _EmptyCatalogueController(),
          ),
          discoveryRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);

      expect(
        (await container.read(myListControllerProvider.future)).items,
        isNotEmpty,
      );
      expect(repository.myListRequestCalls, 1);
      repository.savedIds.clear();

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.dark,
            home: FoundationScreen(user: user, onSignOut: () {}),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('profile-entry-tile')));
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pumpAndSettle();

      expect(repository.myListRequestCalls, 1);
      await tester.tap(_bottomDestination('My List'));
      await tester.pumpAndSettle();

      expect(repository.myListRequestCalls, 2);
      expect(find.text('Your next favourites live here'), findsOneWidget);
    },
  );

  testWidgets('floating bottom navigation preserves all five destinations', (
    tester,
  ) async {
    final controller = _ProfileController();
    await tester.pumpWidget(_harness(controller, onSignOut: () {}));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('profile-entry-tile')));
    await tester.pump(const Duration(milliseconds: 700));

    final navigation = find.byType(TobyBottomNavigation);
    expect(navigation, findsOneWidget);
    for (final label in ['Home', 'Search', 'My List', 'Downloads', 'More']) {
      expect(
        find.descendant(of: navigation, matching: find.text(label)),
        findsOneWidget,
      );
    }
    final safeArea = tester.widget<SafeArea>(
      find.descendant(of: navigation, matching: find.byType(SafeArea)).first,
    );
    expect(safeArea.minimum.left, 10);
    expect(safeArea.minimum.right, 10);
    expect(safeArea.minimum.bottom, 9);

    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('catalogue-search-field')),
      findsOneWidget,
    );
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('discovery-home-scroll')), findsOneWidget);
  });

  testWidgets(
    'every category remains inside the single persistent navigation shell',
    (tester) async {
      final controller = _ProfileController();
      await tester.pumpWidget(
        _harness(
          controller,
          onSignOut: () {},
          catalogueController: _ShellCatalogueController(),
        ),
      );
      await _enterProfileShell(tester);

      for (final category in CatalogueHomeCategory.values) {
        await tester.tap(find.byKey(const ValueKey('home-categories-button')));
        await tester.pumpAndSettle();
        final categoryList = find
            .descendant(
              of: find.byKey(const ValueKey('catalogue-category-list')),
              matching: find.byType(Scrollable),
            )
            .first;
        final categoryButton = find.byKey(
          ValueKey('catalogue-category-${category.name}'),
        );
        await tester.scrollUntilVisible(
          categoryButton,
          240,
          scrollable: categoryList,
        );
        await Scrollable.ensureVisible(
          tester.element(categoryButton),
          alignment: 0.3,
        );
        await tester.pumpAndSettle();
        await tester.tap(categoryButton);
        await tester.pumpAndSettle();

        expect(find.byType(CatalogueCategoriesOverlay), findsNothing);
        expect(find.byType(TobyBottomNavigation), findsOneWidget);
        if (category == CatalogueHomeCategory.home) {
          expect(
            find.byKey(const ValueKey('discovery-home-scroll')),
            findsOneWidget,
          );
        } else {
          expect(find.byType(CatalogueBrowseScreen), findsOneWidget);
          expect(
            find.byKey(const ValueKey('catalogue-filter-back')),
            findsOneWidget,
          );
        }

        await tester.tap(_bottomDestination('Home'));
        await tester.pumpAndSettle();
        expect(find.byType(TobyBottomNavigation), findsOneWidget);
        expect(
          find.byKey(const ValueKey('discovery-home-scroll')),
          findsOneWidget,
        );
      }
    },
  );

  testWidgets(
    'filtered catalogue can open another destination and Home resets it',
    (tester) async {
      final controller = _ProfileController();
      await tester.pumpWidget(
        _harness(
          controller,
          onSignOut: () {},
          catalogueController: _ShellCatalogueController(),
        ),
      );
      await _enterProfileShell(tester);
      await _selectShellCategory(tester, CatalogueHomeCategory.scienceFiction);

      expect(find.byType(TobyBottomNavigation), findsOneWidget);
      expect(
        find.byKey(const ValueKey('catalogue-feature-shell-science')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('catalogue-feature-shell-drama')),
        findsNothing,
      );

      await tester.tap(_bottomDestination('Search'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('catalogue-search-field')),
        findsOneWidget,
      );
      expect(find.byType(TobyBottomNavigation), findsOneWidget);

      await tester.tap(_bottomDestination('Home'));
      await tester.pumpAndSettle();
      expect(find.byType(CatalogueBrowseScreen), findsNothing);
      expect(
        find.byKey(const ValueKey('discovery-home-scroll')),
        findsOneWidget,
      );
      expect(find.byType(TobyBottomNavigation), findsOneWidget);
    },
  );

  testWidgets('Categories close and system Back return predictably to Home', (
    tester,
  ) async {
    final controller = _ProfileController();
    await tester.pumpWidget(
      _harness(
        controller,
        onSignOut: () {},
        catalogueController: _ShellCatalogueController(),
      ),
    );
    await _enterProfileShell(tester);

    await tester.tap(find.byKey(const ValueKey('home-categories-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('catalogue-categories-close')));
    await tester.pumpAndSettle();
    expect(find.byType(CatalogueBrowseScreen), findsNothing);
    expect(find.byType(TobyBottomNavigation), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('home-categories-button')));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(CatalogueBrowseScreen), findsNothing);
    expect(find.byType(TobyBottomNavigation), findsOneWidget);

    await _selectShellCategory(tester, CatalogueHomeCategory.scienceFiction);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(CatalogueBrowseScreen), findsNothing);
    expect(find.byType(TobyBottomNavigation), findsOneWidget);
    expect(find.byKey(const ValueKey('discovery-home-scroll')), findsOneWidget);
  });

  testWidgets('More opens functional profile, account and sign-out actions', (
    tester,
  ) async {
    final controller = _ProfileController();
    var signedOut = false;
    await tester.pumpWidget(
      _harness(controller, onSignOut: () => signedOut = true),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('profile-entry-tile')));
    await tester.pump(const Duration(milliseconds: 700));

    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.byType(MoreSheet), findsOneWidget);
    await tester.tap(find.text('Manage Profile'));
    await tester.pumpAndSettle();
    expect(find.byType(ManageProfileScreen), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('profile-name-field')),
      'Updated Viewer',
    );
    await tester.enterText(
      find.byKey(const ValueKey('profile-bio-field')),
      'Film night regular.',
    );
    await tester.ensureVisible(find.text('Save profile'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save profile'));
    await tester.pumpAndSettle();
    expect(controller.updatedName, 'Updated Viewer');
    expect(controller.updatedBio, 'Film night regular.');
    expect(find.byType(ManageProfileScreen), findsNothing);

    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Account'));
    await tester.pumpAndSettle();
    expect(find.byType(AccountScreen), findsOneWidget);
    expect(find.text('viewer@example.com'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Sign Out'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign Out'));
    expect(signedOut, isTrue);
  });

  testWidgets('profile load failure presents working retry and sign-out', (
    tester,
  ) async {
    final controller = _FailingProfileController();
    var signedOut = false;
    await tester.pumpWidget(
      _harness(controller, onSignOut: () => signedOut = true),
    );
    await tester.pump();

    expect(find.text('We couldn’t load your profile'), findsOneWidget);
    await tester.tap(find.text('Sign Out'));
    expect(signedOut, isTrue);
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(find.byType(ProfileEntryScreen), findsOneWidget);
  });

  for (final testCase in [
    (const Size(393, 852), 1.0),
    (const Size(430, 932), 1.0),
    (const Size(320, 640), 1.0),
    (const Size(768, 1024), 1.0),
    (const Size(393, 852), 2.0),
  ]) {
    testWidgets(
      '${testCase.$1} at ${testCase.$2}x keeps profile entry responsive',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = testCase.$1;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final controller = _ProfileController();
        await tester.pumpWidget(
          _harness(controller, onSignOut: () {}, textScale: testCase.$2),
        );
        await tester.pump();
        expect(find.byType(ProfileEntryScreen), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const ValueKey('profile-entry-tile')));
        await tester.pump();
        expect(find.byType(ProfileLoadingScreen), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pump(const Duration(milliseconds: 700));
        await tester.pumpAndSettle();
        expect(find.byType(ProfileAppShell), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}

Widget _harness(
  ViewingProfileController controller, {
  required VoidCallback onSignOut,
  CatalogueController? catalogueController,
  FakeDiscoveryRepository? discoveryRepository,
  double textScale = 1,
}) {
  final resolvedCatalogueController =
      catalogueController ?? _EmptyCatalogueController();
  return ProviderScope(
    overrides: [
      viewingProfileControllerProvider.overrideWith(() => controller),
      catalogueControllerProvider.overrideWith(
        () => resolvedCatalogueController,
      ),
      discoveryRepositoryProvider.overrideWithValue(
        discoveryRepository ?? FakeDiscoveryRepository(),
      ),
    ],
    child: MaterialApp(
      theme: AppTheme.dark,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: FoundationScreen(user: user, onSignOut: onSignOut),
    ),
  );
}

Future<void> _enterProfileShell(WidgetTester tester) async {
  await tester.pump();
  await tester.tap(find.byKey(const ValueKey('profile-entry-tile')));
  await tester.pump(const Duration(milliseconds: 700));
  await tester.pumpAndSettle();
  expect(find.byType(ProfileAppShell), findsOneWidget);
}

Finder _bottomDestination(String label) => find.descendant(
  of: find.byType(TobyBottomNavigation),
  matching: find.text(label),
);

Future<void> _selectShellCategory(
  WidgetTester tester,
  CatalogueHomeCategory category,
) async {
  await tester.tap(find.byKey(const ValueKey('home-categories-button')));
  await tester.pumpAndSettle();
  final categoryList = find
      .descendant(
        of: find.byKey(const ValueKey('catalogue-category-list')),
        matching: find.byType(Scrollable),
      )
      .first;
  final categoryButton = find.byKey(
    ValueKey('catalogue-category-${category.name}'),
  );
  await tester.scrollUntilVisible(
    categoryButton,
    240,
    scrollable: categoryList,
  );
  await Scrollable.ensureVisible(
    tester.element(categoryButton),
    alignment: 0.3,
  );
  await tester.pumpAndSettle();
  await tester.tap(categoryButton);
  await tester.pumpAndSettle();
}

class _EmptyCatalogueController extends CatalogueController {
  @override
  Future<CatalogueState> build() async =>
      const CatalogueState(items: [], genres: [], filter: CatalogueFilter());
}

class _FeaturedCatalogueController extends CatalogueController {
  @override
  Future<CatalogueState> build() async => const CatalogueState(
    items: [
      CatalogueTitle(
        id: 'feature',
        kind: CatalogueKind.movie,
        title: 'Featured title',
        slug: 'featured-title',
        synopsis: 'A dynamically supplied featured catalogue title.',
        releaseYear: 2026,
        maturityRating: 'PG',
        backdropRef: 'https://media.example.test/feature-backdrop.webp',
        genres: [],
      ),
    ],
    genres: [],
    filter: CatalogueFilter(),
  );
}

class _ShellCatalogueController extends CatalogueController {
  @override
  Future<CatalogueState> build() async => const CatalogueState(
    items: [
      CatalogueTitle(
        id: 'shell-science',
        kind: CatalogueKind.movie,
        title: 'Science Journey',
        slug: 'shell-science',
        synopsis: 'A science-fiction catalogue title.',
        releaseYear: 2026,
        maturityRating: 'PG',
        genres: [
          CatalogueGenre(name: 'Science Fiction', slug: 'science-fiction'),
        ],
      ),
      CatalogueTitle(
        id: 'shell-drama',
        kind: CatalogueKind.movie,
        title: 'Drama Journey',
        slug: 'shell-drama',
        synopsis: 'A dramatic catalogue title.',
        releaseYear: 2026,
        maturityRating: 'PG',
        genres: [CatalogueGenre(name: 'Drama', slug: 'drama')],
      ),
    ],
    genres: [
      CatalogueGenre(name: 'Science Fiction', slug: 'science-fiction'),
      CatalogueGenre(name: 'Drama', slug: 'drama'),
    ],
    filter: CatalogueFilter(),
  );
}

class _StaticProfileController extends ViewingProfileController {
  _StaticProfileController(this.profile);

  final ViewingProfile profile;

  @override
  Future<ViewingProfile> build() async => profile;
}

class _FailingProfileController extends ViewingProfileController {
  @override
  Future<ViewingProfile> build() async => throw StateError('offline');

  @override
  Future<void> retry() async {
    state = const AsyncData(profile);
  }
}

class _ProfileController extends ViewingProfileController {
  String? updatedName;
  String? updatedBio;

  @override
  Future<ViewingProfile> build() async => profile;

  @override
  Future<ViewingProfile> updateName(String name) async {
    updatedName = name.trim();
    final updated = ViewingProfile(id: profile.id, name: name.trim());
    state = AsyncData(updated);
    return updated;
  }

  @override
  Future<ViewingProfile> updateProfile({
    required String name,
    required String? bio,
  }) async {
    updatedName = name.trim();
    updatedBio = bio?.trim();
    final updated = ViewingProfile(
      id: profile.id,
      name: name.trim(),
      bio: updatedBio,
    );
    state = AsyncData(updated);
    return updated;
  }
}
