import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/catalogue/application/catalogue_controller.dart';
import 'package:toby_tv/features/catalogue/domain/catalogue_models.dart';
import 'package:toby_tv/features/catalogue/presentation/catalogue_browse_screen.dart';
import 'package:toby_tv/features/catalogue/presentation/catalogue_home_selector.dart';
import 'package:toby_tv/features/catalogue/presentation/categories_overlay.dart';
import 'package:toby_tv/features/catalogue/presentation/episode_information_screen.dart';
import 'package:toby_tv/features/catalogue/presentation/episode_list.dart';
import 'package:toby_tv/features/catalogue/presentation/movie_details_screen.dart';
import 'package:toby_tv/features/catalogue/presentation/series_details_screen.dart';
import 'package:toby_tv/features/profile/domain/viewing_profile.dart';

import 'catalogue_test_repository.dart';

const profile = ViewingProfile(id: 'profile-1', name: 'Toby Viewer');

void main() {
  testWidgets('Home renders the featured hero and rails in approved order', (
    tester,
  ) async {
    await _pumpHome(tester, FakeCatalogueRepository());
    await tester.pumpAndSettle();

    expect(find.text('Home'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('catalogue-featured-hero')),
      findsOneWidget,
    );
    expect(find.text('Explore'), findsNothing);
    expect(find.byKey(const ValueKey('catalogue-grid')), findsNothing);

    final expectedTitles = [
      'Because you liked…',
      'Continue watching for Toby Viewer',
      'Your Next Watch',
      'My List',
      'Only on Toby TV',
      'Perfect popcorn movies',
      'TV Shows set in New York City',
      'Emmy-winning TV Comedies',
      'US Reality TV',
      'Comedy Movies about Friendship',
      'Because you added…to your list',
      'Because you watched…',
      'Today’s Top Picks for You',
    ];
    expect(CatalogueHomeSelector.railTitles, const [
      'Because you liked…',
      'Continue watching',
      'Your Next Watch',
      'My List',
      'Only on Toby TV',
      'Perfect popcorn movies',
      'TV Shows set in New York City',
      'Emmy-winning TV Comedies',
      'US Reality TV',
      'Comedy Movies about Friendship',
      'Because you added…to your list',
      'Because you watched…',
      'Today’s Top Picks for You',
    ]);
    final homeScrollable = find
        .descendant(
          of: find.byKey(const ValueKey('catalogue-home-scroll')),
          matching: find.byType(Scrollable),
        )
        .first;
    for (final title in expectedTitles) {
      await tester.scrollUntilVisible(
        find.byKey(ValueKey('catalogue-rail-$title')),
        380,
        scrollable: homeScrollable,
      );
      expect(find.text(title), findsOneWidget);
    }
  });

  testWidgets('hero actions are bounded and cards open existing details', (
    tester,
  ) async {
    await _pumpHome(tester, FakeCatalogueRepository());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('catalogue-hero-play')));
    await tester.pump();
    expect(find.text('Playback coming in v0.7'), findsOneWidget);

    await _pumpHome(tester, FakeCatalogueRepository());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('catalogue-hero-my-list')));
    await tester.pump();
    expect(find.text('My List is coming in v0.6'), findsOneWidget);

    await _pumpHome(tester, FakeCatalogueRepository());
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('catalogue-feature-lumen-drift')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(MovieDetailsScreen), findsOneWidget);
    expect(find.text('104 min'), findsOneWidget);
  });

  testWidgets('categories use the exact approved order and close controls', (
    tester,
  ) async {
    expect(
      CatalogueHomeCategory.values.map((category) => category.label).toList(),
      const [
        'Home',
        'My List',
        'Available for download',
        'Action',
        'Anime',
        'Astrology',
        'Book Adaptations',
        'Comedies',
        'Crime',
        'Horror',
        'Kids & Family',
        'Moods',
        'Music and Musicals',
        'Reality',
        'Romance',
        'Sci-Fi',
        'Sports',
        'Thrillers',
      ],
    );

    await _pumpHome(tester, FakeCatalogueRepository());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('catalogue-categories-pill')));
    await tester.pumpAndSettle();
    expect(find.byType(CatalogueCategoriesOverlay), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('catalogue-categories-close')));
    await tester.pumpAndSettle();
    expect(find.byType(CatalogueCategoriesOverlay), findsNothing);

    await tester.tap(find.byKey(const ValueKey('catalogue-categories-pill')));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(CatalogueCategoriesOverlay), findsNothing);
  });

  testWidgets('category selection filters Home and back clears the filter', (
    tester,
  ) async {
    await _pumpHome(tester, FakeCatalogueRepository());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('catalogue-categories-pill')));
    await tester.pumpAndSettle();
    final categoryScrollable = find
        .descendant(
          of: find.byKey(const ValueKey('catalogue-category-list')),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('catalogue-category-scienceFiction')),
      300,
      scrollable: categoryScrollable,
    );
    await tester.drag(categoryScrollable, const Offset(0, -180));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('catalogue-category-scienceFiction')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Categories'), findsOneWidget);
    expect(find.byKey(const ValueKey('catalogue-filter-back')), findsOneWidget);
    expect(find.text('The Quiet Circuit'), findsNothing);
    expect(find.text('Lumen Drift'), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('catalogue-filter-back')));
    await tester.pumpAndSettle();
    expect(find.text('Categories'), findsOneWidget);
    expect(find.text('The Quiet Circuit'), findsWidgets);
  });

  testWidgets('reserved categories show a bounded coming-later state', (
    tester,
  ) async {
    await _pumpHome(tester, FakeCatalogueRepository());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('catalogue-categories-pill')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('catalogue-category-myList')));
    await tester.pumpAndSettle();
    expect(find.text('My List'), findsWidgets);
    expect(find.text('Coming in a later TOBY TV milestone.'), findsOneWidget);
  });

  testWidgets(
    'series season selection and episode information remain functional',
    (tester) async {
      await _pumpScreen(
        tester,
        FakeCatalogueRepository(),
        const SeriesDetailsScreen(slug: 'atlas-station'),
      );
      await tester.pumpAndSettle();

      expect(find.byType(SeriesDetailsScreen), findsOneWidget);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -520));
      await tester.pumpAndSettle();
      expect(find.text('1. The Unsent Map'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('season-selector')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('season-option-2')));
      await tester.pumpAndSettle();
      expect(find.text('1. Signal Garden'), findsOneWidget);

      await tester.tap(find.text('1. Signal Garden'));
      await tester.pumpAndSettle();
      expect(find.byType(EpisodeInformationScreen), findsOneWidget);
      expect(find.text('Season 2  •  Episode 1  •  47 min'), findsOneWidget);
    },
  );

  testWidgets('Home has loading, error, retry and empty states', (
    tester,
  ) async {
    final repository = FakeCatalogueRepository(failBrowseOnce: true);
    await _pumpHome(tester, repository, settle: false);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('We couldn’t load the catalogue'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('catalogue-featured-hero')),
      findsOneWidget,
    );

    await _pumpHome(tester, FakeCatalogueRepository(items: const []));
    await tester.pumpAndSettle();
    expect(find.text('Nothing here just yet'), findsOneWidget);
  });

  testWidgets('unavailable episodes remain clearly disabled', (tester) async {
    const unavailable = [
      CatalogueEpisode(
        id: 'future',
        seasonNumber: 1,
        episodeNumber: 3,
        title: 'Future Signal',
        synopsis: 'This fictional episode is not available yet.',
        runtimeMinutes: 48,
        isAvailable: false,
      ),
    ];
    var selected = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: EpisodeList(
            episodes: unavailable,
            onSelected: (_) => selected = true,
          ),
        ),
      ),
    );
    expect(find.text('Unavailable'), findsOneWidget);
    await tester.tap(find.text('3. Future Signal'));
    expect(selected, isFalse);
  });

  for (final testCase in [
    (const Size(393, 852), 1.0),
    (const Size(430, 932), 1.0),
    (const Size(320, 568), 1.0),
    (const Size(393, 852), 2.0),
  ]) {
    testWidgets(
      'Home is responsive at ${testCase.$1} and ${testCase.$2}x text',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = testCase.$1;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        await _pumpHome(
          tester,
          FakeCatalogueRepository(),
          textScale: testCase.$2,
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('catalogue-featured-hero')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}

Future<void> _pumpHome(
  WidgetTester tester,
  FakeCatalogueRepository repository, {
  bool settle = true,
  double textScale = 1,
}) => _pumpScreen(
  tester,
  repository,
  const CatalogueBrowseScreen(profile: profile),
  settle: settle,
  textScale: textScale,
);

Future<void> _pumpScreen(
  WidgetTester tester,
  FakeCatalogueRepository repository,
  Widget screen, {
  bool settle = true,
  double textScale = 1,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [catalogueRepositoryProvider.overrideWithValue(repository)],
      child: MaterialApp(
        theme: AppTheme.dark,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(body: screen),
      ),
    ),
  );
  if (settle) await tester.pump();
}
