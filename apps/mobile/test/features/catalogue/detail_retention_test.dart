import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/catalogue/application/catalogue_controller.dart';
import 'package:toby_tv/features/catalogue/presentation/movie_details_screen.dart';
import 'package:toby_tv/features/catalogue/presentation/series_details_screen.dart';
import 'package:toby_tv/features/comments/application/comment_controller.dart';
import 'package:toby_tv/features/discovery/application/discovery_controller.dart';

import '../comments/comment_test_repository.dart';
import '../discovery/discovery_test_repository.dart';
import 'catalogue_test_repository.dart';

void main() {
  test(
    'movie details reuse retained data and expire after the time bound',
    () async {
      final repository = FakeCatalogueRepository(items: const [bigBuckBunny]);
      final container = _container(
        repository,
        retention: const Duration(milliseconds: 60),
      );
      addTearDown(container.dispose);
      final provider = movieDetailsProvider('big-buck-bunny');

      var subscription = container.listen(provider, (_, _) {});
      expect(await container.read(provider.future), bigBuckBunny);
      expect(repository.movieCalls, 1);
      subscription.close();

      await Future<void>.delayed(const Duration(milliseconds: 10));
      subscription = container.listen(provider, (_, _) {});
      expect(container.read(provider).value, bigBuckBunny);
      expect(await container.read(provider.future), bigBuckBunny);
      expect(repository.movieCalls, 1);
      subscription.close();

      await Future<void>.delayed(const Duration(milliseconds: 90));
      await container.pump();
      subscription = container.listen(provider, (_, _) {});
      expect(await container.read(provider.future), bigBuckBunny);
      expect(repository.movieCalls, 2);
      subscription.close();
    },
  );

  test('movie refresh retains data during loading and after failure', () async {
    final repository = FakeCatalogueRepository(items: const [bigBuckBunny]);
    final container = _container(repository);
    addTearDown(container.dispose);
    final provider = movieDetailsProvider('big-buck-bunny');
    final subscription = container.listen(provider, (_, _) {});
    addTearDown(subscription.close);

    await container.read(provider.future);
    final refreshGate = Completer<void>();
    repository
      ..movieGate = refreshGate
      ..failMovie = true;
    final failed = Completer<void>();
    final refreshSubscription = container.listen(provider, (_, next) {
      if (next.hasError && !failed.isCompleted) failed.complete();
    });
    addTearDown(refreshSubscription.close);

    container.invalidate(provider);
    await container.pump();
    expect(container.read(provider).isRefreshing, isTrue);
    expect(container.read(provider).value, bigBuckBunny);

    refreshGate.complete();
    await failed.future;
    expect(container.read(provider).hasError, isTrue);
    expect(container.read(provider).value, bigBuckBunny);
    expect(repository.movieCalls, 2);
  });

  test(
    'series retains loaded season state without preloading other seasons',
    () async {
      final repository = FakeCatalogueRepository();
      final container = _container(repository);
      addTearDown(container.dispose);
      final seriesProvider = seriesDetailsProvider('atlas-station');
      final seasonsProvider = seriesSeasonsProvider('atlas-station');
      const seasonTwoRequest = (slug: 'atlas-station', seasonNumber: 2);
      final episodesProvider = seasonEpisodesProvider(seasonTwoRequest);
      final selectedProvider = seriesSelectedSeasonProvider('atlas-station');

      var seriesSubscription = container.listen(seriesProvider, (_, _) {});
      var seasonsSubscription = container.listen(seasonsProvider, (_, _) {});
      var selectedSubscription = container.listen(selectedProvider, (_, _) {});
      var episodesSubscription = container.listen(episodesProvider, (_, _) {});
      await Future.wait([
        container.read(seriesProvider.future),
        container.read(seasonsProvider.future),
        container.read(episodesProvider.future),
      ]);
      container.read(selectedProvider.notifier).select(2);

      expect(repository.seriesCalls, 1);
      expect(repository.seasonsCalls, 1);
      expect(repository.episodeListCalls, {2: 1});
      seriesSubscription.close();
      seasonsSubscription.close();
      selectedSubscription.close();
      episodesSubscription.close();

      await Future<void>.delayed(const Duration(milliseconds: 10));
      seriesSubscription = container.listen(seriesProvider, (_, _) {});
      seasonsSubscription = container.listen(seasonsProvider, (_, _) {});
      selectedSubscription = container.listen(selectedProvider, (_, _) {});
      episodesSubscription = container.listen(episodesProvider, (_, _) {});
      expect(container.read(seriesProvider).value, atlasStation);
      expect(container.read(seasonsProvider).value, atlasSeasons);
      expect(container.read(episodesProvider).value, [atlasEpisodes.last]);
      expect(container.read(selectedProvider), 2);
      expect(repository.seriesCalls, 1);
      expect(repository.seasonsCalls, 1);
      expect(repository.episodeListCalls, {2: 1});

      seriesSubscription.close();
      seasonsSubscription.close();
      selectedSubscription.close();
      episodesSubscription.close();
    },
  );

  test(
    'episode details retain per key and different titles never share state',
    () async {
      final repository = FakeCatalogueRepository(
        items: const [bigBuckBunny, lumenDrift, atlasStation],
      );
      final container = _container(repository);
      addTearDown(container.dispose);
      const episodeRequest = (
        slug: 'atlas-station',
        seasonNumber: 2,
        episodeNumber: 1,
      );
      final episodeProvider = episodeDetailsProvider(episodeRequest);

      var episodeSubscription = container.listen(episodeProvider, (_, _) {});
      await container.read(episodeProvider.future);
      episodeSubscription.close();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      episodeSubscription = container.listen(episodeProvider, (_, _) {});
      expect(await container.read(episodeProvider.future), atlasEpisodes.last);
      expect(repository.episodeDetailsCalls, {(2, 1): 1});

      final bunnyProvider = movieDetailsProvider('big-buck-bunny');
      final lumenProvider = movieDetailsProvider('lumen-drift');
      final bunnySubscription = container.listen(bunnyProvider, (_, _) {});
      final lumenSubscription = container.listen(lumenProvider, (_, _) {});
      final values = await Future.wait([
        container.read(bunnyProvider.future),
        container.read(lumenProvider.future),
      ]);
      expect(values, [bigBuckBunny, lumenDrift]);
      expect(repository.movieCalls, 2);

      episodeSubscription.close();
      bunnySubscription.close();
      lumenSubscription.close();
    },
  );

  testWidgets(
    'reopening a movie renders retained authoritative data immediately',
    (tester) async {
      final repository = FakeCatalogueRepository(items: const [bigBuckBunny]);
      await tester.pumpWidget(_app(repository));

      await tester.tap(find.byKey(const ValueKey('open-movie')));
      await tester.pumpAndSettle();
      expect(find.text(bigBuckBunny.synopsis), findsOneWidget);
      expect(repository.movieCalls, 1);
      Navigator.of(tester.element(find.byType(MovieDetailsScreen))).pop();
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('open-movie')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.text(bigBuckBunny.synopsis), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(repository.movieCalls, 1);
    },
  );

  testWidgets('series reopening restores selected season and loaded episodes', (
    tester,
  ) async {
    final repository = FakeCatalogueRepository();
    await tester.pumpWidget(_app(repository));

    await tester.tap(find.byKey(const ValueKey('open-series')));
    await tester.pumpAndSettle();
    expect(repository.episodeListCalls, {1: 1});
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -520));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('season-selector')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('season-option-2')));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -520));
    await tester.pumpAndSettle();
    expect(find.text('1. Signal Garden'), findsOneWidget);
    expect(repository.episodeListCalls, {1: 1, 2: 1});
    Navigator.of(tester.element(find.byType(SeriesDetailsScreen))).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('open-series')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.text('Season 2'), findsOneWidget);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -520));
    await tester.pumpAndSettle();
    expect(find.text('1. Signal Garden'), findsOneWidget);
    expect(repository.seriesCalls, 1);
    expect(repository.seasonsCalls, 1);
    expect(repository.episodeListCalls, {1: 1, 2: 1});
  });

  testWidgets('movie background refresh keeps content visible on failure', (
    tester,
  ) async {
    final repository = FakeCatalogueRepository(items: const [bigBuckBunny]);
    await tester.pumpWidget(_app(repository));
    await tester.tap(find.byKey(const ValueKey('open-movie')));
    await tester.pumpAndSettle();

    final refreshGate = Completer<void>();
    repository
      ..movieGate = refreshGate
      ..failMovie = true;
    final container = ProviderScope.containerOf(
      tester.element(find.byType(MovieDetailsScreen)),
    );
    container.invalidate(movieDetailsProvider('big-buck-bunny'));
    await tester.pump();
    expect(find.text(bigBuckBunny.synopsis), findsOneWidget);
    expect(find.text('Checking current availability…'), findsOneWidget);

    refreshGate.complete();
    await tester.pumpAndSettle();
    expect(find.text(bigBuckBunny.synopsis), findsOneWidget);
    expect(
      find.text('Current availability could not be checked.'),
      findsOneWidget,
    );
  });
}

ProviderContainer _container(
  FakeCatalogueRepository repository, {
  Duration retention = const Duration(minutes: 2),
}) => ProviderContainer(
  overrides: [
    catalogueRepositoryProvider.overrideWithValue(repository),
    catalogueDetailRetentionDurationProvider.overrideWithValue(retention),
  ],
);

Widget _app(FakeCatalogueRepository repository) => ProviderScope(
  overrides: [
    catalogueRepositoryProvider.overrideWithValue(repository),
    commentRepositoryProvider.overrideWithValue(FakeCommentRepository()),
    homeDiscoveryOwnerProvider.overrideWithValue('test-account'),
    discoveryRepositoryProvider.overrideWithValue(FakeDiscoveryRepository()),
  ],
  child: MaterialApp(theme: AppTheme.dark, home: const _DetailsLauncher()),
);

class _DetailsLauncher extends StatelessWidget {
  const _DetailsLauncher();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        TextButton(
          key: const ValueKey('open-movie'),
          onPressed: () => Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) => const MovieDetailsScreen(slug: 'big-buck-bunny'),
            ),
          ),
          child: const Text('Open movie'),
        ),
        TextButton(
          key: const ValueKey('open-series'),
          onPressed: () => Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) => const SeriesDetailsScreen(slug: 'atlas-station'),
            ),
          ),
          child: const Text('Open series'),
        ),
      ],
    ),
  );
}
