import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/features/discovery/application/discovery_controller.dart';
import 'package:toby_tv/features/discovery/domain/discovery_models.dart';

import 'discovery_test_repository.dart';

void main() {
  test(
    'confirmed removal updates both presentations without Home reload',
    () async {
      final original = _progress(
        id: 'progress-movie',
        positionSeconds: 90,
        lastWatchedAt: DateTime.utc(2026, 9, 1, 12),
      );
      final repository = FakeDiscoveryRepository()..progressItems.add(original);
      final container = _container(repository);
      addTearDown(container.dispose);

      final initialHome = await container.read(homeDiscoveryProvider.future);
      await container.read(continueWatchingControllerProvider.future);
      final unrelatedRail = initialHome.rails.singleWhere(
        (rail) => rail.key == 'recently-added',
      );
      final reconciliationGate = Completer<void>();
      repository.continueWatchingGate = reconciliationGate;

      await container
          .read(continueWatchingControllerProvider.notifier)
          .remove(original.id);

      final home = container.read(homeDiscoveryProvider).requireValue;
      expect(home.continueWatching, isEmpty);
      expect(
        identical(
          unrelatedRail,
          home.rails.singleWhere((rail) => rail.key == 'recently-added'),
        ),
        isTrue,
      );
      expect(
        container.read(continueWatchingControllerProvider).requireValue.items,
        isEmpty,
      );
      expect(repository.removeProgressCalls, 1);
      expect(repository.homeCalls, 1);
      expect(repository.continueWatchingCalls, 2);

      reconciliationGate.complete();
      await container
          .read(continueWatchingControllerProvider.notifier)
          .reconcile();
      expect(repository.homeCalls, 1);
      expect(repository.continueWatchingCalls, 2);
    },
  );

  test('failed removal preserves Home and Continue Watching state', () async {
    final original = _progress(
      id: 'progress-movie',
      positionSeconds: 90,
      lastWatchedAt: DateTime.utc(2026, 9, 1, 12),
    );
    final repository = FakeDiscoveryRepository()
      ..progressItems.add(original)
      ..failRemoveProgress = true;
    final container = _container(repository);
    addTearDown(container.dispose);

    await Future.wait([
      container.read(homeDiscoveryProvider.future),
      container.read(continueWatchingControllerProvider.future),
    ]);

    await expectLater(
      container
          .read(continueWatchingControllerProvider.notifier)
          .remove(original.id),
      throwsStateError,
    );

    expect(
      container.read(homeDiscoveryProvider).requireValue.continueWatching,
      [original],
    );
    expect(
      container.read(continueWatchingControllerProvider).requireValue.items,
      [original],
    );
    expect(repository.removeProgressCalls, 1);
    expect(repository.homeCalls, 1);
    expect(repository.continueWatchingCalls, 1);
  });

  test(
    'rapid duplicate removal shares one mutation and reconciliation',
    () async {
      final original = _progress(
        id: 'progress-movie',
        positionSeconds: 90,
        lastWatchedAt: DateTime.utc(2026, 9, 1, 12),
      );
      final repository = FakeDiscoveryRepository()..progressItems.add(original);
      final container = _container(repository);
      addTearDown(container.dispose);
      await Future.wait([
        container.read(homeDiscoveryProvider.future),
        container.read(continueWatchingControllerProvider.future),
      ]);
      final removalGate = Completer<void>();
      final reconciliationGate = Completer<void>();
      repository
        ..removeProgressGate = removalGate
        ..continueWatchingGate = reconciliationGate;
      final controller = container.read(
        continueWatchingControllerProvider.notifier,
      );

      final first = controller.remove(original.id);
      final second = controller.remove(original.id);
      expect(identical(first, second), isTrue);
      expect(repository.removeProgressCalls, 1);

      removalGate.complete();
      await Future.wait([first, second]);
      expect(repository.removeProgressCalls, 1);
      expect(repository.continueWatchingCalls, 2);

      reconciliationGate.complete();
      await controller.reconcile();
      expect(repository.continueWatchingCalls, 2);
    },
  );

  test(
    'confirmed progress is thresholded, deduplicated, ordered, and completed',
    () async {
      final repository = FakeDiscoveryRepository();
      final container = _container(repository);
      addTearDown(container.dispose);
      await container.read(continueWatchingControllerProvider.future);
      final controller = container.read(
        continueWatchingControllerProvider.notifier,
      );

      controller.applyConfirmedProgress(
        _progress(
          id: 'progress-movie',
          positionSeconds: 30,
          lastWatchedAt: DateTime.utc(2026, 9, 1, 10),
        ),
      );
      expect(
        container.read(continueWatchingControllerProvider).requireValue.items,
        isEmpty,
      );

      controller.applyConfirmedProgress(
        _progress(
          id: 'progress-movie',
          positionSeconds: 60,
          lastWatchedAt: DateTime.utc(2026, 9, 1, 10),
        ),
      );
      controller.applyConfirmedProgress(
        _progress(
          id: 'progress-series',
          positionSeconds: 80,
          lastWatchedAt: DateTime.utc(2026, 9, 1, 11),
          series: true,
        ),
      );
      controller.applyConfirmedProgress(
        _progress(
          id: 'progress-movie',
          positionSeconds: 120,
          lastWatchedAt: DateTime.utc(2026, 9, 1, 12),
        ),
      );
      var items = container
          .read(continueWatchingControllerProvider)
          .requireValue
          .items;
      expect(items.map((item) => item.id), [
        'progress-movie',
        'progress-series',
      ]);
      expect(items.first.positionSeconds, 120);

      controller.applyConfirmedProgress(
        _progress(
          id: 'progress-movie',
          positionSeconds: 540,
          lastWatchedAt: DateTime.utc(2026, 9, 1, 13),
          completed: true,
        ),
      );
      items = container
          .read(continueWatchingControllerProvider)
          .requireValue
          .items;
      expect(items.map((item) => item.id), ['progress-series']);
    },
  );

  test('failed reconciliation preserves confirmed local removal', () async {
    final original = _progress(
      id: 'progress-movie',
      positionSeconds: 90,
      lastWatchedAt: DateTime.utc(2026, 9, 1, 12),
    );
    final repository = FakeDiscoveryRepository()..progressItems.add(original);
    final container = _container(repository);
    addTearDown(container.dispose);
    await Future.wait([
      container.read(homeDiscoveryProvider.future),
      container.read(continueWatchingControllerProvider.future),
    ]);
    repository.failContinueWatching = true;

    await container
        .read(continueWatchingControllerProvider.notifier)
        .remove(original.id);
    await Future<void>.delayed(Duration.zero);

    expect(
      container.read(homeDiscoveryProvider).requireValue.continueWatching,
      isEmpty,
    );
    expect(
      container.read(continueWatchingControllerProvider).requireValue.items,
      isEmpty,
    );
    expect(
      container.read(continueWatchingControllerProvider).hasError,
      isFalse,
    );
    expect(repository.homeCalls, 1);
    expect(repository.continueWatchingCalls, 2);
  });
}

ProviderContainer _container(FakeDiscoveryRepository repository) =>
    ProviderContainer(
      overrides: [discoveryRepositoryProvider.overrideWithValue(repository)],
    );

ContinueWatchingItem _progress({
  required String id,
  required int positionSeconds,
  required DateTime lastWatchedAt,
  bool completed = false,
  bool series = false,
}) => ContinueWatchingItem(
  id: id,
  title: series ? testDiscoverySeries : testDiscoveryMovie,
  positionSeconds: positionSeconds,
  durationSeconds: 600,
  completed: completed,
  lastWatchedAt: lastWatchedAt,
);
