import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';
import 'package:toby_tv/features/auth/presentation/sign_in_email_screen.dart';
import 'package:toby_tv/features/catalogue/application/catalogue_controller.dart';
import 'package:toby_tv/features/catalogue/domain/catalogue_models.dart';
import 'package:toby_tv/features/catalogue/presentation/movie_details_screen.dart';
import 'package:toby_tv/features/discovery/application/discovery_controller.dart';
import 'package:toby_tv/features/discovery/presentation/home_screen.dart';
import 'package:toby_tv/features/discovery/presentation/my_list_screen.dart';
import 'package:toby_tv/features/discovery/presentation/search_screen.dart';
import 'package:toby_tv/features/profile/domain/viewing_profile.dart';
import 'package:toby_tv/features/profile/presentation/account_screen.dart';
import 'package:toby_tv/features/profile/presentation/more_sheet.dart';
import 'package:toby_tv/features/profile/presentation/toby_bottom_navigation.dart';

import '../../features/catalogue/catalogue_test_repository.dart';
import '../../features/discovery/discovery_test_repository.dart';

const _profile = ViewingProfile(id: 'profile-theme', name: 'Toby Viewer');
const _user = AuthUser(
  id: 'user-theme',
  displayName: 'Toby Viewer',
  email: 'viewer@example.com',
);
const _themeMovie = CatalogueTitle(
  id: 'theme-movie',
  kind: CatalogueKind.movie,
  title: 'Theme Movie',
  slug: 'theme-movie',
  synopsis: 'A safe local fixture for theme coverage.',
  releaseYear: 2026,
  maturityRating: 'PG',
  runtimeMinutes: 90,
  genres: [CatalogueGenre(name: 'Drama', slug: 'drama')],
);

void main() {
  for (final testCase in [('Light', AppTheme.light), ('Dark', AppTheme.dark)]) {
    testWidgets('${testCase.$1} theme reaches representative app surfaces', (
      tester,
    ) async {
      final theme = testCase.$2;
      final tokens = theme.extension<TobySemanticColors>()!;

      await _pumpDiscovery(
        tester,
        theme,
        const HomeScreen(
          profile: _profile,
          onShowMyList: _noop,
          onShowContinueWatching: _noop,
        ),
      );
      expect(
        tester
            .widget<Material>(find.byKey(const ValueKey('home-theme-surface')))
            .color,
        tokens.pageBackground,
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: theme,
            home: const Scaffold(body: MoreSheet(showAdmin: true)),
          ),
        ),
      );
      await tester.pump();
      final moreSurface = tester
          .widget<Material>(
            find.byKey(const ValueKey('more-sheet-theme-surface')),
          )
          .color!;
      expect(moreSurface.a, lessThan(1));
      expect(
        moreSurface.computeLuminance(),
        testCase.$1 == 'Dark' ? lessThan(0.02) : greaterThan(0.8),
      );
      expect(
        find.byKey(const ValueKey('more-sheet-backdrop-filter')),
        findsOneWidget,
      );

      await _pumpDiscovery(tester, theme, const SearchScreen());
      expect(
        tester
            .widget<Material>(
              find.byKey(const ValueKey('search-theme-surface')),
            )
            .color,
        Theme.of(
          tester.element(find.byKey(const ValueKey('search-theme-surface'))),
        ).extension<TobySemanticColors>()!.pageBackground,
      );

      await _pumpDiscovery(tester, theme, const MyListScreen(onExplore: _noop));
      expect(
        tester
            .widget<Material>(
              find.byKey(const ValueKey('my-list-theme-surface')),
            )
            .color,
        tokens.pageBackground,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const AccountScreen(
            user: _user,
            profile: _profile,
            onSignOut: _noop,
          ),
        ),
      );
      expect(
        tester
            .widget<Scaffold>(
              find.byKey(const ValueKey('account-theme-surface')),
            )
            .backgroundColor,
        Theme.of(
          tester.element(find.byKey(const ValueKey('account-theme-surface'))),
        ).extension<TobySemanticColors>()!.pageBackground,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const SignInEmailScreen(
            onBack: _noop,
            onContinue: _ignoreEmail,
            onCreateAccount: _noop,
          ),
        ),
      );
      expect(
        tester
            .widget<Scaffold>(find.byKey(const ValueKey('auth-theme-surface')))
            .backgroundColor,
        tokens.pageBackground,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            catalogueRepositoryProvider.overrideWithValue(
              FakeCatalogueRepository(items: const [_themeMovie]),
            ),
          ],
          child: MaterialApp(
            theme: theme,
            home: const MovieDetailsScreen(slug: 'theme-movie'),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(
        tester
            .widget<Scaffold>(
              find.byKey(const ValueKey('movie-details-theme-surface')),
            )
            .backgroundColor,
        tokens.pageBackground,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Light More sheet and navigation use readable semantic colors', (
    tester,
  ) async {
    final tokens = AppTheme.light.extension<TobySemanticColors>()!;
    expect(
      _contrast(tokens.primaryText, tokens.pageBackground),
      greaterThan(4.5),
    );
    expect(
      _contrast(tokens.secondaryText, tokens.pageBackground),
      greaterThan(4.5),
    );

    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        child: MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: const MoreSheet(),
            bottomNavigationBar: TobyBottomNavigation(
              currentIndex: 0,
              onSelected: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final moreRow = tester.widget<ListTile>(find.byType(ListTile).first);
    expect(moreRow.hoverColor, tokens.selectedSurface);
    expect(moreRow.focusColor, tokens.selectedSurface);
    final searchIcon = tester.widget<Icon>(find.byIcon(Icons.search_rounded));
    expect(searchIcon.color, tokens.secondaryText);
    expect(tokens.secondaryText.computeLuminance(), lessThan(0.2));
  });

  testWidgets('Light Home and More remain overflow-free at 200% text', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(393, 852);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          discoveryRepositoryProvider.overrideWithValue(
            FakeDiscoveryRepository(titles: const [_themeMovie]),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: const HomeScreen(
            profile: _profile,
            onShowMyList: _noop,
            onShowContinueWatching: _noop,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        child: MaterialApp(
          theme: AppTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: const Scaffold(body: MoreSheet(showAdmin: true)),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}

Future<void> _pumpDiscovery(
  WidgetTester tester,
  ThemeData theme,
  Widget screen,
) async {
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        discoveryRepositoryProvider.overrideWithValue(
          FakeDiscoveryRepository(titles: const [_themeMovie]),
        ),
      ],
      child: MaterialApp(theme: theme, home: screen),
    ),
  );
  await tester.pumpAndSettle();
}

double _contrast(Color foreground, Color background) {
  final lighter = foreground.computeLuminance() > background.computeLuminance()
      ? foreground
      : background;
  final darker = identical(lighter, foreground) ? background : foreground;
  return (lighter.computeLuminance() + 0.05) /
      (darker.computeLuminance() + 0.05);
}

void _noop() {}
void _ignoreEmail(String _) {}
