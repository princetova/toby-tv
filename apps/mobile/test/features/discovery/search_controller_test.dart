import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';
import 'package:toby_tv/features/catalogue/domain/catalogue_models.dart';
import 'package:toby_tv/features/discovery/application/discovery_controller.dart';
import 'package:toby_tv/features/discovery/presentation/search_screen.dart';

import 'discovery_test_repository.dart';

void main() {
  test(
    'first search uses initial loading and then publishes results',
    () async {
      final repository = FakeDiscoveryRepository();
      final gate = Completer<void>();
      repository.searchGates[repository.searchKey('Big Buck')] = gate;
      final container = _container(repository);
      addTearDown(container.dispose);
      await container.read(catalogueSearchProvider.future);

      final search = container
          .read(catalogueSearchProvider.notifier)
          .search('  Big   Buck  ');

      expect(container.read(catalogueSearchProvider).isLoading, isTrue);
      expect(repository.searchCalls, 1);
      gate.complete();
      await search;

      final result = container.read(catalogueSearchProvider).requireValue;
      expect(result.query, 'Big Buck');
      expect(result.items.single, testDiscoveryMovie);
      expect(result.isRefreshing, isFalse);
    },
  );

  test('refinement preserves prior results while refreshing', () async {
    final repository = FakeDiscoveryRepository();
    final container = _container(repository);
    addTearDown(container.dispose);
    await container.read(catalogueSearchProvider.future);
    final controller = container.read(catalogueSearchProvider.notifier);
    await controller.search('Big Buck');
    final gate = Completer<void>();
    repository.searchGates[repository.searchKey('Atlas Station')] = gate;

    final refinement = controller.search('Atlas Station');

    final refreshing = container.read(catalogueSearchProvider).requireValue;
    expect(refreshing.query, 'Atlas Station');
    expect(refreshing.items.single, testDiscoveryMovie);
    expect(refreshing.isRefreshing, isTrue);
    gate.complete();
    await refinement;
    final result = container.read(catalogueSearchProvider).requireValue;
    expect(result.items.single, testDiscoverySeries);
    expect(result.isRefreshing, isFalse);
  });

  test('identical concurrent searches share one repository request', () async {
    final repository = FakeDiscoveryRepository();
    final gate = Completer<void>();
    final key = repository.searchKey('Big Buck');
    repository.searchGates[key] = gate;
    final container = _container(repository);
    addTearDown(container.dispose);
    await container.read(catalogueSearchProvider.future);
    final controller = container.read(catalogueSearchProvider.notifier);

    final first = controller.search('Big Buck');
    final second = controller.search(' big   buck ');

    expect(repository.searchCallsByKey[key], 1);
    gate.complete();
    await Future.wait([first, second]);
    expect(repository.searchCallsByKey[key], 1);
    expect(
      container.read(catalogueSearchProvider).requireValue.items.single,
      testDiscoveryMovie,
    );
  });

  test('latest query wins when responses finish out of order', () async {
    final repository = FakeDiscoveryRepository();
    final firstGate = Completer<void>();
    final secondGate = Completer<void>();
    repository.searchGates[repository.searchKey('first')] = firstGate;
    repository.searchGates[repository.searchKey('second')] = secondGate;
    repository.searchResultsByKey[repository.searchKey('first')] = const [
      testDiscoveryMovie,
    ];
    repository.searchResultsByKey[repository.searchKey('second')] = const [
      testDiscoverySeries,
    ];
    final container = _container(repository);
    addTearDown(container.dispose);
    await container.read(catalogueSearchProvider.future);
    final controller = container.read(catalogueSearchProvider.notifier);

    final first = controller.search('first');
    final second = controller.search('second');
    secondGate.complete();
    await second;
    expect(
      container.read(catalogueSearchProvider).requireValue.items.single,
      testDiscoverySeries,
    );

    firstGate.complete();
    await first;
    final result = container.read(catalogueSearchProvider).requireValue;
    expect(result.query, 'second');
    expect(result.items.single, testDiscoverySeries);
  });

  test(
    'failed refinement preserves prior results and exposes retry state',
    () async {
      final repository = FakeDiscoveryRepository();
      final container = _container(repository);
      addTearDown(container.dispose);
      await container.read(catalogueSearchProvider.future);
      final controller = container.read(catalogueSearchProvider.notifier);
      await controller.search('Big Buck');
      final key = repository.searchKey('Atlas Station');
      repository.failingSearchKeys.add(key);

      await controller.search('Atlas Station');

      final result = container.read(catalogueSearchProvider).requireValue;
      expect(result.query, 'Atlas Station');
      expect(result.items.single, testDiscoveryMovie);
      expect(result.hasRefreshError, isTrue);
      expect(result.isRefreshing, isFalse);
      expect(result.nextCursor, isNull);
    },
  );

  test('failed initial request exits loading into an error', () async {
    final repository = FakeDiscoveryRepository();
    repository.failingSearchKeys.add(repository.searchKey('missing'));
    final container = _container(repository);
    addTearDown(container.dispose);
    await container.read(catalogueSearchProvider.future);

    await container.read(catalogueSearchProvider.notifier).search('missing');

    final result = container.read(catalogueSearchProvider);
    expect(result.hasError, isTrue);
    expect(result.isLoading, isFalse);
  });

  test('retry preserves results and deduplicates an active retry', () async {
    final repository = FakeDiscoveryRepository();
    final container = _container(repository);
    addTearDown(container.dispose);
    await container.read(catalogueSearchProvider.future);
    final controller = container.read(catalogueSearchProvider.notifier);
    await controller.search('Big Buck');
    final key = repository.searchKey('Atlas Station');
    repository.failingSearchKeys.add(key);
    await controller.search('Atlas Station');
    repository.failingSearchKeys.remove(key);
    final gate = Completer<void>();
    repository.searchGates[key] = gate;

    final first = controller.retry();
    final second = controller.retry();

    final refreshing = container.read(catalogueSearchProvider).requireValue;
    expect(refreshing.items.single, testDiscoveryMovie);
    expect(refreshing.isRefreshing, isTrue);
    expect(repository.searchCallsByKey[key], 2);
    gate.complete();
    await Future.wait([first, second]);
    expect(repository.searchCallsByKey[key], 2);
    expect(
      container.read(catalogueSearchProvider).requireValue.items.single,
      testDiscoverySeries,
    );
  });

  test('clearing the query resets the intended initial state', () async {
    final repository = FakeDiscoveryRepository();
    final container = _container(repository);
    addTearDown(container.dispose);
    await container.read(catalogueSearchProvider.future);
    final controller = container.read(catalogueSearchProvider.notifier);
    await controller.search('Big Buck');

    await controller.search('   ');

    final result = container.read(catalogueSearchProvider).requireValue;
    expect(result.query, isEmpty);
    expect(result.items, isEmpty);
    expect(result.isRefreshing, isFalse);
  });

  test(
    'load-more failure preserves results and exposes a bounded retry',
    () async {
      final repository = FakeDiscoveryRepository();
      final firstKey = repository.searchKey('story');
      final nextKey = repository.searchKey('story', cursor: 'next-page');
      repository.searchResultsByKey[firstKey] = const [testDiscoveryMovie];
      repository.searchNextCursorByKey[firstKey] = 'next-page';
      repository.searchResultsByKey[nextKey] = const [testDiscoverySeries];
      repository.searchErrorsByKey[nextKey] = TimeoutException('timed out');
      final container = _container(repository);
      addTearDown(container.dispose);
      await container.read(catalogueSearchProvider.future);
      final controller = container.read(catalogueSearchProvider.notifier);
      await controller.search('story');

      await controller.loadMore();

      final failed = container.read(catalogueSearchProvider).requireValue;
      expect(failed.items, const [testDiscoveryMovie]);
      expect(failed.nextCursor, 'next-page');
      expect(failed.hasLoadMoreError, isTrue);

      repository.searchErrorsByKey.remove(nextKey);
      await controller.loadMore();
      final recovered = container.read(catalogueSearchProvider).requireValue;
      expect(recovered.items, const [testDiscoveryMovie, testDiscoverySeries]);
      expect(recovered.hasLoadMoreError, isFalse);
    },
  );

  test(
    'different filter keys use separate requests and latest filter wins',
    () async {
      final repository = FakeDiscoveryRepository();
      final movieKey = repository.searchKey('story', kind: CatalogueKind.movie);
      final seriesKey = repository.searchKey(
        'story',
        kind: CatalogueKind.series,
      );
      final movieGate = Completer<void>();
      final seriesGate = Completer<void>();
      repository.searchGates[movieKey] = movieGate;
      repository.searchGates[seriesKey] = seriesGate;
      repository.searchResultsByKey[movieKey] = const [testDiscoveryMovie];
      repository.searchResultsByKey[seriesKey] = const [testDiscoverySeries];
      final container = _container(repository);
      addTearDown(container.dispose);
      await container.read(catalogueSearchProvider.future);
      final controller = container.read(catalogueSearchProvider.notifier);

      final movies = controller.search('story', kind: CatalogueKind.movie);
      final series = controller.search('story', kind: CatalogueKind.series);

      expect(repository.searchCallsByKey[movieKey], 1);
      expect(repository.searchCallsByKey[seriesKey], 1);
      seriesGate.complete();
      await series;
      movieGate.complete();
      await movies;
      final result = container.read(catalogueSearchProvider).requireValue;
      expect(result.kind, CatalogueKind.series);
      expect(result.items.single, testDiscoverySeries);
    },
  );

  testWidgets('Search keeps results visible during refinement', (tester) async {
    final repository = FakeDiscoveryRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [discoveryRepositoryProvider.overrideWithValue(repository)],
        child: MaterialApp(theme: AppTheme.dark, home: const SearchScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('catalogue-search-field')),
      'Big Buck',
    );
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.text('Big Buck Bunny'), findsOneWidget);

    final gate = Completer<void>();
    repository.searchGates[repository.searchKey('Atlas Station')] = gate;
    await tester.enterText(
      find.byKey(const ValueKey('catalogue-search-field')),
      'Atlas Station',
    );
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();

    expect(find.text('Big Buck Bunny'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('catalogue-search-refreshing')),
      findsOneWidget,
    );
    gate.complete();
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('catalogue-search-results')),
        matching: find.text('Atlas Station'),
      ),
      findsOneWidget,
    );
    expect(find.text('Big Buck Bunny'), findsNothing);
  });

  testWidgets('clearing text cancels a pending debounced search', (
    tester,
  ) async {
    final repository = FakeDiscoveryRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [discoveryRepositoryProvider.overrideWithValue(repository)],
        child: MaterialApp(theme: AppTheme.dark, home: const SearchScreen()),
      ),
    );
    await tester.pumpAndSettle();

    final field = find.byKey(const ValueKey('catalogue-search-field'));
    await tester.enterText(field, 'Big Buck');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byKey(const ValueKey('catalogue-search-clear')));
    await tester.pump(const Duration(milliseconds: 400));

    expect(repository.searchCalls, 0);
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    expect(find.text('Start with a story'), findsOneWidget);
  });

  testWidgets('keyboard submission cancels the pending debounce', (
    tester,
  ) async {
    final repository = FakeDiscoveryRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [discoveryRepositoryProvider.overrideWithValue(repository)],
        child: MaterialApp(theme: AppTheme.dark, home: const SearchScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('catalogue-search-field')),
      'Big Buck',
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 400));

    expect(repository.searchCalls, 1);
    expect(find.text('Big Buck Bunny'), findsOneWidget);
  });

  for (final scenario in <({Object error, String title})>[
    (
      error: TimeoutException('search timed out'),
      title: 'Search is taking longer than usual',
    ),
    (
      error: const AuthApiException(
        code: 'UNAUTHORIZED',
        message: 'Authentication is required.',
        statusCode: 401,
      ),
      title: 'Search needs your sign-in',
    ),
    (
      error: const AuthApiException(
        code: 'HTTP_503',
        message: 'Service unavailable.',
        statusCode: 503,
      ),
      title: 'Search is temporarily unavailable',
    ),
    (
      error: const FormatException('invalid payload'),
      title: 'Search could not be loaded',
    ),
  ]) {
    testWidgets('Search safely classifies ${scenario.title}', (tester) async {
      final repository = FakeDiscoveryRepository();
      repository.searchErrorsByKey[repository.searchKey('failure')] =
          scenario.error;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            discoveryRepositoryProvider.overrideWithValue(repository),
          ],
          child: MaterialApp(theme: AppTheme.dark, home: const SearchScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('catalogue-search-field')),
        'failure',
      );
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      expect(find.text(scenario.title), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.textContaining('TimeoutException'), findsNothing);
      expect(find.textContaining('HTTP_503'), findsNothing);
    });
  }

  for (final viewport in <({Size size, double scale})>[
    (size: const Size(320, 568), scale: 1),
    (size: const Size(393, 852), scale: 2),
  ]) {
    testWidgets(
      'Search remains usable at ${viewport.size} and ${viewport.scale}x text',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = viewport.size;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              discoveryRepositoryProvider.overrideWithValue(
                FakeDiscoveryRepository(),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.dark,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(viewport.scale)),
                child: child!,
              ),
              home: const SearchScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('catalogue-search-field')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('catalogue-search-hero')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'result transitions retain focused search chrome without duplicate calls',
    (tester) async {
      final repository = FakeDiscoveryRepository();
      final key = repository.searchKey('Big Buck');
      final gate = Completer<void>();
      repository.searchGates[key] = gate;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            discoveryRepositoryProvider.overrideWithValue(repository),
          ],
          child: MaterialApp(theme: AppTheme.dark, home: const SearchScreen()),
        ),
      );
      await tester.pumpAndSettle();

      final field = find.byKey(const ValueKey('catalogue-search-field'));
      await tester.tap(field);
      await tester.enterText(field, 'Big Buck');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump();
      final fieldBefore = tester.widget<TextField>(field);
      final editableBefore = tester.state<EditableTextState>(
        find.byType(EditableText),
      );
      final focusNode = tester
          .widget<EditableText>(find.byType(EditableText))
          .focusNode;
      final headerBefore = tester.widget<Text>(find.text('Search TOBY TV'));
      expect(focusNode.hasFocus, isTrue);
      expect(repository.searchCallsByKey[key], 1);

      gate.complete();
      await tester.pumpAndSettle();

      expect(identical(tester.widget<TextField>(field), fieldBefore), isTrue);
      expect(
        identical(
          tester.state<EditableTextState>(find.byType(EditableText)),
          editableBefore,
        ),
        isTrue,
      );
      expect(
        identical(
          tester.widget<Text>(find.text('Search TOBY TV')),
          headerBefore,
        ),
        isTrue,
      );
      expect(focusNode.hasFocus, isTrue);
      expect(fieldBefore.controller!.text, 'Big Buck');
      expect(repository.searchCallsByKey[key], 1);
    },
  );
}

ProviderContainer _container(FakeDiscoveryRepository repository) =>
    ProviderContainer(
      overrides: [discoveryRepositoryProvider.overrideWithValue(repository)],
    );
