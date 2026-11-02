import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/features/catalogue/application/catalogue_controller.dart';
import 'package:toby_tv/features/catalogue/domain/catalogue_models.dart';

import 'catalogue_test_repository.dart';

void main() {
  test('loads, filters and appends stable catalogue pages', () async {
    final repository = FakeCatalogueRepository();
    final container = ProviderContainer(
      overrides: [catalogueRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);

    var state = await container.read(catalogueControllerProvider.future);
    expect(state.items.map((item) => item.title), [
      'Lumen Drift',
      'The Quiet Circuit',
    ]);
    expect(state.nextCursor, 'next');

    await container.read(catalogueControllerProvider.notifier).loadMore();
    state = container.read(catalogueControllerProvider).requireValue;
    expect(state.items.last.title, 'Atlas Station');
    expect(state.nextCursor, isNull);

    await container
        .read(catalogueControllerProvider.notifier)
        .selectKind(CatalogueKind.series);
    state = container.read(catalogueControllerProvider).requireValue;
    expect(state.items.single.title, 'Atlas Station');
  });

  test('retry recovers from a friendly load failure', () async {
    final repository = FakeCatalogueRepository(failBrowseOnce: true);
    final container = ProviderContainer(
      overrides: [catalogueRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);

    await expectLater(
      container.read(catalogueControllerProvider.future),
      throwsStateError,
    );
    await container.read(catalogueControllerProvider.notifier).retry();
    expect(container.read(catalogueControllerProvider).hasValue, isTrue);
    expect(repository.browseCalls, 2);
  });

  test('pagination keeps the first occurrence of duplicate titles', () async {
    final repository = FakeCatalogueRepository(duplicateSecondPage: true);
    final container = ProviderContainer(
      overrides: [catalogueRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);

    await container.read(catalogueControllerProvider.future);
    await container.read(catalogueControllerProvider.notifier).loadMore();

    final state = container.read(catalogueControllerProvider).requireValue;
    expect(state.items.map((title) => title.id), [
      'movie-1',
      'movie-2',
      'series-1',
    ]);
  });

  test('identical concurrent movie detail reads share one request', () async {
    final gate = Completer<void>();
    final repository = FakeCatalogueRepository(
      items: const [bigBuckBunny],
      movieGate: gate,
    );
    final container = ProviderContainer(
      overrides: [catalogueRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);

    final first = container.read(movieDetailsProvider('big-buck-bunny').future);
    final second = container.read(
      movieDetailsProvider('big-buck-bunny').future,
    );
    await Future<void>.delayed(Duration.zero);

    expect(repository.movieCalls, 1);
    gate.complete();
    final results = await Future.wait([first, second]);
    expect(results, everyElement(bigBuckBunny));
    expect(repository.movieCalls, 1);
  });
}
