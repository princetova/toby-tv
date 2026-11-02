import 'dart:async';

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
import 'package:toby_tv/features/catalogue/presentation/widgets/catalogue_artwork.dart';
import 'package:toby_tv/features/catalogue/presentation/widgets/catalogue_home_widgets.dart';
import 'package:toby_tv/features/discovery/application/discovery_controller.dart';
import 'package:toby_tv/features/discovery/domain/discovery_models.dart';
import 'package:toby_tv/features/profile/domain/viewing_profile.dart';

import '../discovery/discovery_test_repository.dart';
import 'catalogue_test_repository.dart';

const profile = ViewingProfile(id: 'profile-1', name: 'Toby Viewer');
const remoteLumenDrift = CatalogueTitle(
  id: 'movie-remote',
  kind: CatalogueKind.movie,
  title: 'Lumen Drift',
  slug: 'lumen-drift',
  synopsis: 'A survey pilot follows a ribbon of light beyond the mapped edge.',
  releaseYear: 2026,
  maturityRating: 'PG',
  runtimeMinutes: 104,
  posterRef: 'https://media.example.test/lumen-poster.webp',
  backdropRef: 'https://media.example.test/lumen-backdrop.webp',
  genres: [drama, scienceFiction],
);

void main() {
  testWidgets('Browse renders no unsupported recommendation rails', (
    tester,
  ) async {
    await _pumpHome(tester, FakeCatalogueRepository());
    await tester.pumpAndSettle();

    expect(find.text('Browse'), findsOneWidget);
    expect(find.text('Explore the available catalogue'), findsOneWidget);
    expect(find.text('Lumen Drift'), findsOneWidget);
    expect(find.text('Explore'), findsNothing);
    expect(
      find.byKey(const ValueKey('catalogue-artwork-fallback')),
      findsWidgets,
    );
    final homeBrand = find.byType(TobyHomeBrand);
    expect(homeBrand, findsOneWidget);
    final monogram = tester.widget<Image>(
      find.descendant(of: homeBrand, matching: find.byType(Image)),
    );
    expect(
      monogram.image,
      const AssetImage('assets/branding/toby_tv_monogram2.png'),
    );
    expect(
      tester.getSize(find.byKey(const ValueKey('toby-home-monogram'))),
      const Size.square(38),
    );
    expect(find.text('TT'), findsNothing);

    expect(find.byType(CatalogueHomeRail), findsNothing);
    expect(find.text('Because you liked…'), findsNothing);
    expect(find.text('Only on Toby TV'), findsNothing);
    expect(find.text('Today’s Top Picks for You'), findsNothing);
  });

  testWidgets('API artwork references drive dynamic detail and episode slots', (
    tester,
  ) async {
    final repository = FakeCatalogueRepository(items: const [remoteLumenDrift]);
    await _pumpScreen(
      tester,
      repository,
      const MovieDetailsScreen(
        slug: 'lumen-drift',
        initialTitle: remoteLumenDrift,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(MovieDetailsScreen), findsOneWidget);
    expect(
      find.byKey(
        const ValueKey(
          'catalogue-artwork-network-https://media.example.test/lumen-backdrop.webp',
        ),
      ),
      findsOneWidget,
    );

    final episode = CatalogueEpisode(
      id: 'episode-with-art',
      seasonNumber: 1,
      episodeNumber: 1,
      title: 'Remote Artwork',
      synopsis: 'The API supplies this episode artwork reference.',
      runtimeMinutes: 42,
      artworkRef:
          'https://image.mux.com/episode-signed-id/thumbnail.jpg?token=temporary',
      artworkExpiresAt: DateTime.now().add(const Duration(minutes: 5)),
      isAvailable: true,
    );
    await _pumpScreen(
      tester,
      repository,
      EpisodeList(episodes: [episode], onSelected: (_) {}),
    );
    await tester.pump();
    expect(
      find.byKey(
        const ValueKey(
          'catalogue-artwork-network-https://image.mux.com/episode-signed-id/thumbnail.jpg?token=temporary',
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets('artwork refs fail safely without any slug-to-asset mapping', (
    tester,
  ) async {
    expect(CatalogueArtworkVariant.poster.aspectRatio, closeTo(2 / 3, 0.001));
    expect(
      CatalogueArtworkVariant.backdrop.aspectRatio,
      closeTo(16 / 9, 0.001),
    );

    await _pumpArtwork(tester, null);
    expect(
      find.byKey(const ValueKey('catalogue-artwork-fallback')),
      findsOneWidget,
    );

    await _pumpArtwork(tester, 'lumen-drift');
    expect(
      find.byKey(const ValueKey('catalogue-artwork-fallback')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('toby-wordmark')), findsOneWidget);

    await _pumpArtwork(tester, 'https://invalid.invalid/missing.webp');
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('catalogue-artwork-fallback')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('expired signed artwork shows fallback and reload retry', (
    tester,
  ) async {
    var retries = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: SizedBox(
            width: 160,
            height: 90,
            child: CatalogueArtwork(
              reference:
                  'https://image.mux.com/signed-id/thumbnail.jpg?token=expired',
              expiresAt: DateTime.now().subtract(const Duration(seconds: 1)),
              onRetry: () => retries++,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(
      find.byKey(const ValueKey('catalogue-artwork-fallback')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('catalogue-artwork-retry')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('catalogue-artwork-retry')));
    expect(retries, 1);
  });

  test('catalogue responses retain signed artwork expiry metadata', () {
    final title = CatalogueTitle.fromJson({
      'id': 'movie-3',
      'kind': 'MOVIE',
      'title': 'Big Buck Bunny',
      'slug': 'big-buck-bunny',
      'synopsis': 'Open movie',
      'releaseYear': 2008,
      'maturityRating': 'G',
      'posterRef':
          'https://image.mux.com/signed-id/thumbnail.jpg?token=temporary',
      'backdropRef':
          'https://image.mux.com/signed-id/thumbnail.jpg?token=temporary',
      'artworkExpiresAt': '2026-08-09T12:05:00.000Z',
      'genres': <Object>[],
    });

    expect(title.posterRef, contains('token=temporary'));
    expect(title.artworkExpiresAt, DateTime.parse('2026-08-09T12:05:00.000Z'));
  });

  test('artwork decode size follows rendered pixels and remains bounded', () {
    expect(
      catalogueArtworkDecodeSize(
        const BoxConstraints.tightFor(width: 120, height: 180),
        3,
      ),
      (width: 360, height: null),
    );
    expect(
      catalogueArtworkDecodeSize(
        const BoxConstraints.tightFor(width: 1200, height: 900),
        4,
      ),
      (width: 2048, height: null),
    );
    expect(catalogueArtworkDecodeSize(const BoxConstraints(maxHeight: 90), 2), (
      width: null,
      height: 180,
    ));
  });

  testWidgets('Browse cards open existing details', (tester) async {
    await _pumpHome(tester, FakeCatalogueRepository());
    await tester.pumpAndSettle();

    final lumenDrift = find.text('Lumen Drift').first;
    await tester.ensureVisible(lumenDrift);
    await tester.tap(lumenDrift);
    await tester.pumpAndSettle();
    expect(find.byType(MovieDetailsScreen), findsOneWidget);
    expect(find.text('104 min'), findsOneWidget);
  });

  testWidgets('Browse loads the next page and exposes a bounded retry', (
    tester,
  ) async {
    final repository = FakeCatalogueRepository(failLoadMoreOnce: true);
    await _pumpHome(tester, repository);
    await tester.pump();

    expect(find.text('Atlas Station'), findsNothing);
    tester
        .widget<OutlinedButton>(
          find.byKey(const ValueKey('catalogue-load-more')),
        )
        .onPressed!();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Retry loading titles'), findsOneWidget);
    expect(find.text('Lumen Drift'), findsOneWidget);

    tester
        .widget<OutlinedButton>(
          find.byKey(const ValueKey('catalogue-load-more')),
        )
        .onPressed!();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Atlas Station'), findsOneWidget);
    expect(repository.browseCalls, 3);
  });

  testWidgets('Series filter continues paging until a matching title exists', (
    tester,
  ) async {
    final repository = FakeCatalogueRepository();
    await _pumpHome(tester, repository);
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('catalogue-series-pill')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Series'), findsWidgets);
    expect(find.text('Atlas Station'), findsOneWidget);
    expect(find.text('Lumen Drift'), findsNothing);
    expect(repository.browseCalls, 2);
  });

  testWidgets('rapid Browse title taps push only one details route', (
    tester,
  ) async {
    final observer = _CountingNavigatorObserver();
    await _pumpScreen(
      tester,
      FakeCatalogueRepository(),
      const CatalogueBrowseScreen(profile: profile),
      navigatorObservers: [observer],
    );
    await tester.pump();

    final titleCard = find
        .ancestor(of: find.text('Lumen Drift'), matching: find.byType(InkWell))
        .first;
    final onTap = tester.widget<InkWell>(titleCard).onTap!;
    onTap();
    onTap();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(observer.pushCount, 2);
    expect(find.byType(MovieDetailsScreen), findsOneWidget);
  });

  testWidgets(
    'Movie Details renders preliminary metadata then applies authoritative details',
    (tester) async {
      const preliminary = CatalogueTitle(
        id: 'movie-fast-details',
        kind: CatalogueKind.movie,
        title: 'Fast Details',
        slug: 'fast-details',
        synopsis: 'Metadata already supplied by Home.',
        releaseYear: 2025,
        maturityRating: 'PG',
        runtimeMinutes: 88,
        backdropRef: 'https://media.example.test/preview.webp',
        playbackAvailable: true,
        genres: [drama],
      );
      const authoritative = CatalogueTitle(
        id: 'movie-fast-details',
        kind: CatalogueKind.movie,
        title: 'Fast Details',
        slug: 'fast-details',
        synopsis: 'Authoritative metadata returned by the API.',
        releaseYear: 2026,
        maturityRating: 'PG-13',
        runtimeMinutes: 91,
        backdropRef: 'https://media.example.test/current.webp',
        playbackAvailable: true,
        genres: [drama, scienceFiction],
      );
      final gate = Completer<void>();
      final repository = FakeCatalogueRepository(
        items: const [authoritative],
        movieGate: gate,
      );
      await _pumpScreen(
        tester,
        repository,
        const MovieDetailsScreen(
          slug: 'fast-details',
          initialTitle: preliminary,
        ),
        settle: false,
      );
      await tester.pump();

      expect(find.text('Metadata already supplied by Home.'), findsOneWidget);
      expect(find.text('88 min'), findsOneWidget);
      expect(find.text('Checking availability…'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.descendant(
                of: find.byKey(const ValueKey('movie-details-play')),
                matching: find.byType(FilledButton),
              ),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.byKey(const ValueKey('movie-download-action')),
            )
            .onPressed,
        isNull,
      );
      expect(repository.movieCalls, 1);

      gate.complete();
      await tester.pumpAndSettle();

      expect(
        find.text('Authoritative metadata returned by the API.'),
        findsOneWidget,
      );
      expect(find.text('Metadata already supplied by Home.'), findsNothing);
      expect(find.text('91 min'), findsOneWidget);
      expect(find.text('Play'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.descendant(
                of: find.byKey(const ValueKey('movie-details-play')),
                matching: find.byType(FilledButton),
              ),
            )
            .onPressed,
        isNotNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.byKey(const ValueKey('movie-download-action')),
            )
            .onPressed,
        isNotNull,
      );
    },
  );

  testWidgets(
    'failed details refresh retains preliminary metadata and can retry',
    (tester) async {
      const preliminary = CatalogueTitle(
        id: 'movie-refresh-failure',
        kind: CatalogueKind.movie,
        title: 'Still Visible',
        slug: 'refresh-failure',
        synopsis: 'Safe preliminary metadata.',
        releaseYear: 2026,
        maturityRating: 'PG',
        playbackAvailable: true,
        genres: [drama],
      );
      final repository = FakeCatalogueRepository(
        items: const [preliminary],
        failMovie: true,
      );
      await _pumpScreen(
        tester,
        repository,
        const MovieDetailsScreen(
          slug: 'refresh-failure',
          initialTitle: preliminary,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Safe preliminary metadata.'), findsOneWidget);
      expect(
        find.text('Current availability could not be checked.'),
        findsOneWidget,
      );
      expect(find.text('We couldn’t load the catalogue'), findsNothing);
      expect(find.text('Checking availability…'), findsOneWidget);

      repository.failMovie = false;
      tester
          .widget<TextButton>(
            find.byKey(const ValueKey('movie-details-refresh-retry')),
          )
          .onPressed!();
      await tester.pumpAndSettle();

      expect(repository.movieCalls, 2);
      expect(
        find.text('Current availability could not be checked.'),
        findsNothing,
      );
      expect(find.text('Play'), findsOneWidget);
    },
  );

  testWidgets(
    'Movie Details uses a cinematic desktop hero without removing actions',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 900);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      await _pumpScreen(
        tester,
        FakeCatalogueRepository(items: const [remoteLumenDrift]),
        const MovieDetailsScreen(
          slug: 'lumen-drift',
          initialTitle: remoteLumenDrift,
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(
          const ValueKey(
            'catalogue-artwork-network-https://media.example.test/lumen-poster.webp',
          ),
        ),
        findsOneWidget,
      );
      final poster = find.byKey(
        const ValueKey('catalogue-details-poster-ratio'),
      );
      expect(poster, findsOneWidget);
      expect(
        tester.widget<AspectRatio>(poster).aspectRatio,
        CatalogueArtworkVariant.poster.aspectRatio,
      );
      expect(tester.getSize(poster), const Size(190, 285));
      expect(find.byKey(const ValueKey('movie-details-play')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('catalogue-details-actions-panel')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('movie-download-action')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('movie-share-action')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('movie-details-synopsis')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Movie Details keeps its mobile hero compact and readable', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await _pumpScreen(
      tester,
      FakeCatalogueRepository(items: const [remoteLumenDrift]),
      const MovieDetailsScreen(
        slug: 'lumen-drift',
        initialTitle: remoteLumenDrift,
      ),
      textScale: 1.3,
    );
    await tester.pumpAndSettle();

    expect(find.text('Lumen Drift'), findsOneWidget);
    expect(find.byKey(const ValueKey('movie-details-play')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Movie Details supports narrow 200 percent text and long metadata',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      const title = CatalogueTitle(
        id: 'long-detail-movie',
        kind: CatalogueKind.movie,
        title: 'The Long Journey Beyond the Last Visible Horizon',
        slug: 'long-detail-movie',
        synopsis:
            'A patient crew follows a fading transmission across an unmapped region while the mission changes around them.',
        releaseYear: 2026,
        maturityRating: 'TV-14',
        runtimeMinutes: 147,
        playbackAvailable: true,
        genres: [
          CatalogueGenre(
            name: 'Science Fiction Drama',
            slug: 'science-fiction',
          ),
          CatalogueGenre(name: 'Character Adventure', slug: 'adventure'),
        ],
      );

      await _pumpScreen(
        tester,
        FakeCatalogueRepository(items: const [title]),
        const MovieDetailsScreen(slug: 'long-detail-movie'),
        textScale: 2,
      );
      await tester.pumpAndSettle();

      expect(find.text(title.title), findsOneWidget);
      expect(find.byKey(const ValueKey('movie-details-play')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('rapid Movie Play taps push only one player route', (
    tester,
  ) async {
    final observer = _CountingNavigatorObserver();
    await _pumpScreen(
      tester,
      FakeCatalogueRepository(items: const [bigBuckBunny]),
      const MovieDetailsScreen(
        slug: 'big-buck-bunny',
        initialTitle: bigBuckBunny,
      ),
      navigatorObservers: [observer],
    );
    await tester.pumpAndSettle();
    final initialPushes = observer.pushCount;
    final button = tester.widget<FilledButton>(
      find.descendant(
        of: find.byKey(const ValueKey('movie-details-play')),
        matching: find.byType(FilledButton),
      ),
    );

    button.onPressed!();
    button.onPressed!();

    expect(observer.pushCount, initialPushes + 1);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
  });

  testWidgets('failed initial details request exits loading with an error', (
    tester,
  ) async {
    await _pumpScreen(
      tester,
      FakeCatalogueRepository(failMovie: true),
      const MovieDetailsScreen(slug: 'missing-details'),
    );
    await tester.pumpAndSettle();

    expect(find.text('We couldn’t load the catalogue'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Retry'), findsOneWidget);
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
    expect(find.text('My List'), findsOneWidget);
    expect(find.text('Available for download'), findsOneWidget);
    final initialScrollable = tester.state<ScrollableState>(
      find
          .descendant(
            of: find.byKey(const ValueKey('catalogue-category-list')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(initialScrollable.position.pixels, 0);
    final closeRect = tester.getRect(
      find.byKey(const ValueKey('catalogue-categories-close')),
    );
    final categoryList = find.byKey(const ValueKey('catalogue-category-list'));
    final listRect = tester.getRect(categoryList);
    final categoryLabels = find.descendant(
      of: categoryList,
      matching: find.byType(Text),
    );
    for (final element in categoryLabels.evaluate()) {
      final renderBox = element.renderObject! as RenderBox;
      final labelRect = renderBox.localToGlobal(Offset.zero) & renderBox.size;
      expect(closeRect.overlaps(labelRect.intersect(listRect)), isFalse);
    }
    await tester.tap(find.byKey(const ValueKey('catalogue-categories-close')));
    await tester.pumpAndSettle();
    expect(find.byType(CatalogueCategoriesOverlay), findsNothing);

    await tester.tap(find.byKey(const ValueKey('catalogue-categories-pill')));
    await tester.pumpAndSettle();
    final reopenedScrollable = tester.state<ScrollableState>(
      find
          .descendant(
            of: find.byKey(const ValueKey('catalogue-category-list')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(reopenedScrollable.position.pixels, 0);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('My List'), findsOneWidget);
    expect(find.text('Available for download'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('catalogue-categories-close')));
    await tester.pumpAndSettle();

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

    expect(find.text('Sci-Fi'), findsOneWidget);
    expect(find.byKey(const ValueKey('catalogue-filter-back')), findsOneWidget);
    expect(find.text('The Quiet Circuit'), findsNothing);
    expect(find.text('Lumen Drift'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('catalogue-filter-back')));
    await tester.pumpAndSettle();
    expect(find.text('Browse'), findsOneWidget);
    expect(find.byKey(const ValueKey('catalogue-filter-back')), findsNothing);
    expect(find.text('Lumen Drift'), findsOneWidget);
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
      expect(find.text('S2 E1'), findsOneWidget);
      expect(find.text('47 min'), findsOneWidget);
    },
  );

  testWidgets(
    'series details resumes the exact saved episode and marks its row',
    (tester) async {
      final discovery = FakeDiscoveryRepository(titles: const [atlasStation])
        ..progressItems.add(
          ContinueWatchingItem(
            id: 'atlas-episode-two-progress',
            title: atlasStation,
            episode: atlasEpisodes[1],
            positionSeconds: 630,
            durationSeconds: 2760,
            completed: false,
            lastWatchedAt: DateTime.utc(2026, 10, 17),
          ),
        );
      await _pumpScreen(
        tester,
        FakeCatalogueRepository(),
        const SeriesDetailsScreen(slug: 'atlas-station'),
        discoveryRepository: discovery,
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('series-resume-label')), findsOneWidget);
      expect(find.text('S1 E2 · A Borrowed Horizon'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('episode-progress-episode-2')),
        findsOneWidget,
      );

      final play = find.byKey(const ValueKey('series-details-play'));
      await tester.ensureVisible(play);
      await tester.tap(play);
      await tester.pumpAndSettle();
      expect(find.byType(EpisodeInformationScreen), findsOneWidget);
      expect(find.text('S1 E2'), findsOneWidget);
      expect(find.text('46 min'), findsOneWidget);
    },
  );

  testWidgets('series Play requires a currently playable episode', (
    tester,
  ) async {
    await _pumpScreen(
      tester,
      FakeCatalogueRepository(
        episodeItems: const [
          CatalogueEpisode(
            id: 'processing-episode',
            seasonNumber: 1,
            episodeNumber: 1,
            title: 'Still Processing',
            synopsis: 'The episode is visible but its media is not ready.',
            runtimeMinutes: 44,
            isAvailable: true,
          ),
        ],
      ),
      const SeriesDetailsScreen(slug: 'atlas-station'),
    );
    await tester.pumpAndSettle();

    expect(find.text('No playable episodes'), findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.descendant(
        of: find.byKey(const ValueKey('series-details-play')),
        matching: find.byType(FilledButton),
      ),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('completed series progress does not become a Resume action', (
    tester,
  ) async {
    final discovery = FakeDiscoveryRepository(titles: const [atlasStation])
      ..progressItems.add(
        ContinueWatchingItem(
          id: 'completed-episode-progress',
          title: atlasStation,
          episode: atlasEpisodes[1],
          positionSeconds: 2760,
          durationSeconds: 2760,
          completed: true,
          lastWatchedAt: DateTime.utc(2026, 10, 17),
        ),
      );
    await _pumpScreen(
      tester,
      FakeCatalogueRepository(),
      const SeriesDetailsScreen(slug: 'atlas-station'),
      discoveryRepository: discovery,
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('series-resume-label')), findsNothing);
    expect(find.text('Play'), findsOneWidget);
  });

  testWidgets('rapid Series episode launches push only one route', (
    tester,
  ) async {
    final observer = _CountingNavigatorObserver();
    await _pumpScreen(
      tester,
      FakeCatalogueRepository(),
      const SeriesDetailsScreen(slug: 'atlas-station'),
      navigatorObservers: [observer],
    );
    await tester.pumpAndSettle();
    final initialPushes = observer.pushCount;
    final button = tester.widget<FilledButton>(
      find.descendant(
        of: find.byKey(const ValueKey('series-details-play')),
        matching: find.byType(FilledButton),
      ),
    );

    button.onPressed!();
    button.onPressed!();
    await tester.pump();

    expect(observer.pushCount, initialPushes + 1);
  });

  testWidgets('series progress is reloaded when the account owner changes', (
    tester,
  ) async {
    final firstRepository =
        FakeDiscoveryRepository(titles: const [atlasStation])
          ..progressItems.add(
            ContinueWatchingItem(
              id: 'first-owner-progress',
              title: atlasStation,
              episode: atlasEpisodes[1],
              positionSeconds: 630,
              durationSeconds: 2760,
              completed: false,
              lastWatchedAt: DateTime.utc(2026, 10, 17),
            ),
          );
    final secondRepository = FakeDiscoveryRepository(
      titles: const [atlasStation],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          catalogueRepositoryProvider.overrideWithValue(
            FakeCatalogueRepository(),
          ),
          homeDiscoveryOwnerProvider.overrideWith(
            (ref) => ref.watch(_detailOwnerProvider),
          ),
          discoveryRepositoryProvider.overrideWith(
            (ref) => ref.watch(_detailOwnerProvider) == 'account-a'
                ? firstRepository
                : secondRepository,
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const SeriesDetailsScreen(slug: 'atlas-station'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('series-resume-label')), findsOneWidget);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(SeriesDetailsScreen)),
    );
    container.read(_detailOwnerProvider.notifier).select('account-b');
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('series-resume-label')), findsNothing);
    expect(find.text('Play'), findsOneWidget);
  });

  testWidgets('series details remains usable on a compact phone viewport', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await _pumpScreen(
      tester,
      FakeCatalogueRepository(),
      const SeriesDetailsScreen(slug: 'atlas-station'),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('series-details-play')), findsOneWidget);
    expect(find.byKey(const ValueKey('season-selector')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('series and episode rows support narrow 200 percent text', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await _pumpScreen(
      tester,
      FakeCatalogueRepository(),
      const SeriesDetailsScreen(slug: 'atlas-station'),
      textScale: 2,
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -520));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('series-details-play')), findsOneWidget);
    expect(find.text('1. The Unsent Map'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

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
    expect(find.text('Lumen Drift'), findsOneWidget);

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
    (const Size(768, 1024), 1.0),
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
        expect(find.text('Browse'), findsOneWidget);
        expect(find.text('Lumen Drift'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}

Future<void> _pumpArtwork(WidgetTester tester, String? reference) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 120,
            height: 180,
            child: CatalogueArtwork(reference: reference),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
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
  FakeDiscoveryRepository? discoveryRepository,
  List<NavigatorObserver> navigatorObservers = const [],
}) async {
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        catalogueRepositoryProvider.overrideWithValue(repository),
        homeDiscoveryOwnerProvider.overrideWithValue('test-account'),
        discoveryRepositoryProvider.overrideWithValue(
          discoveryRepository ?? FakeDiscoveryRepository(),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.dark,
        navigatorObservers: navigatorObservers,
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

final _detailOwnerProvider = NotifierProvider<_DetailOwnerController, String?>(
  _DetailOwnerController.new,
);

class _DetailOwnerController extends Notifier<String?> {
  @override
  String? build() => 'account-a';

  void select(String owner) => state = owner;
}

class _CountingNavigatorObserver extends NavigatorObserver {
  int pushCount = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushCount++;
    super.didPush(route, previousRoute);
  }
}
