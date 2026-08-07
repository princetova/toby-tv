import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/catalogue/application/catalogue_controller.dart';
import 'package:toby_tv/features/catalogue/domain/catalogue_models.dart';
import 'package:toby_tv/features/catalogue/presentation/catalogue_browse_screen.dart';
import 'package:toby_tv/features/catalogue/presentation/episode_information_screen.dart';
import 'package:toby_tv/features/catalogue/presentation/episode_list.dart';
import 'package:toby_tv/features/catalogue/presentation/movie_details_screen.dart';
import 'package:toby_tv/features/catalogue/presentation/series_details_screen.dart';
import 'package:toby_tv/features/catalogue/presentation/widgets/catalogue_states.dart';
import 'package:toby_tv/features/profile/domain/viewing_profile.dart';

import 'catalogue_test_repository.dart';

const profile = ViewingProfile(id: 'profile-1', name: 'Toby Viewer');

void main() {
  testWidgets('browse filters titles and opens bounded movie details', (
    tester,
  ) async {
    await _pump(tester, FakeCatalogueRepository());
    await tester.pumpAndSettle();

    expect(find.text('Explore'), findsOneWidget);
    expect(find.text('Lumen Drift'), findsOneWidget);
    await tester.tap(find.text('Movies'));
    await tester.pumpAndSettle();
    expect(find.text('Atlas Station'), findsNothing);

    await tester.tap(find.text('Lumen Drift'));
    await tester.pumpAndSettle();
    expect(find.byType(MovieDetailsScreen), findsOneWidget);
    expect(find.text('104 min'), findsOneWidget);
    await tester.tap(find.text('Play'));
    await tester.pump();
    expect(
      find.text('Playback is coming in a later milestone.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'series season selection and episode information are functional',
    (tester) async {
      await _pump(tester, FakeCatalogueRepository());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Load more'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Atlas Station'));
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
      expect(
        find.text('Playback and downloads are planned for later milestones.'),
        findsOneWidget,
      );
    },
  );

  testWidgets('browse has loading, error, retry and empty states', (
    tester,
  ) async {
    final repository = FakeCatalogueRepository(failBrowseOnce: true);
    await _pump(tester, repository, settle: false);
    expect(find.byType(CatalogueLoadingState), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('We couldn’t load the catalogue'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Lumen Drift'), findsOneWidget);

    await _pump(tester, FakeCatalogueRepository(items: const []));
    await tester.pumpAndSettle();
    expect(find.text('Nothing here just yet'), findsOneWidget);
  });

  testWidgets('unavailable episodes are clearly distinguished and disabled', (
    tester,
  ) async {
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
      'browse is responsive at ${testCase.$1} and ${testCase.$2}x text',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = testCase.$1;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        await _pump(tester, FakeCatalogueRepository(), textScale: testCase.$2);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('catalogue-grid')), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}

Future<void> _pump(
  WidgetTester tester,
  FakeCatalogueRepository repository, {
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
        home: const CatalogueBrowseScreen(profile: profile),
      ),
    ),
  );
  if (settle) await tester.pump();
}
