import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/features/discovery/application/discovery_controller.dart';
import 'package:toby_tv/features/discovery/domain/discovery_models.dart';

import 'discovery_test_repository.dart';

void main() {
  test(
    'minimal progress does not trigger broad post-player refreshes',
    () async {
      final fixture = await _Fixture.create();
      addTearDown(fixture.dispose);
      final session = fixture.session();

      await session.save(
        const Duration(seconds: 20),
        const Duration(minutes: 10),
      );
      await Future.wait([session.finish(), session.finish()]);

      expect(fixture.repository.homeCalls, 1);
      expect(fixture.repository.continueWatchingCalls, 1);
      expect(fixture.home.continueWatching, isEmpty);
      expect(fixture.continueWatching.items, isEmpty);
    },
  );

  test('effectively unchanged saved progress avoids broad refreshes', () async {
    final initial = _progress(positionSeconds: 120);
    final fixture = await _Fixture.create(initialProgress: initial);
    addTearDown(fixture.dispose);
    final session = fixture.session(initialProgress: initial);

    await session.save(
      const Duration(seconds: 122),
      const Duration(minutes: 10),
    );
    await session.finish();

    expect(fixture.home.continueWatching.single.positionSeconds, 122);
    expect(fixture.continueWatching.items.single.positionSeconds, 122);
    expect(fixture.repository.homeCalls, 1);
    expect(fixture.repository.continueWatchingCalls, 1);
  });

  test(
    'confirmed progress merges locally before one deduplicated reconciliation',
    () async {
      final fixture = await _Fixture.create();
      addTearDown(fixture.dispose);
      final homeGate = Completer<void>();
      final continueGate = Completer<void>();
      fixture.repository
        ..homeGate = homeGate
        ..continueWatchingGate = continueGate;
      final session = fixture.session();

      await session.save(
        const Duration(minutes: 2),
        const Duration(minutes: 10),
      );

      expect(fixture.home.continueWatching.single.positionSeconds, 120);
      expect(fixture.continueWatching.items.single.positionSeconds, 120);

      final firstFinish = session.finish();
      final secondFinish = session.finish();
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(fixture.repository.homeCalls, 2);
      expect(fixture.repository.continueWatchingCalls, 2);
      expect(fixture.home.continueWatching.single.positionSeconds, 120);
      expect(fixture.continueWatching.items.single.positionSeconds, 120);

      homeGate.complete();
      continueGate.complete();
      await Future.wait([firstFinish, secondFinish]);

      expect(fixture.repository.homeCalls, 2);
      expect(fixture.repository.continueWatchingCalls, 2);
    },
  );

  test('completion removes local Continue Watching presentation', () async {
    final initial = _progress(positionSeconds: 120);
    final fixture = await _Fixture.create(initialProgress: initial);
    addTearDown(fixture.dispose);
    final session = fixture.session(initialProgress: initial);

    await session.save(const Duration(minutes: 9), const Duration(minutes: 10));

    expect(fixture.home.continueWatching, isEmpty);
    expect(fixture.continueWatching.items, isEmpty);
    await session.finish();
    expect(fixture.home.continueWatching, isEmpty);
    expect(fixture.continueWatching.items, isEmpty);
  });

  test('failed background reconciliation preserves merged progress', () async {
    final initial = _progress(positionSeconds: 120);
    final fixture = await _Fixture.create(initialProgress: initial);
    addTearDown(fixture.dispose);
    fixture.repository
      ..failHome = true
      ..failContinueWatching = true;
    final session = fixture.session(initialProgress: initial);

    await session.save(const Duration(minutes: 4), const Duration(minutes: 10));
    await session.finish();

    expect(fixture.home.continueWatching.single.positionSeconds, 240);
    expect(fixture.continueWatching.items.single.positionSeconds, 240);
    expect(fixture.repository.homeCalls, 2);
    expect(fixture.repository.continueWatchingCalls, 2);
  });

  test(
    'multiple confirmed exit saves still reconcile each resource once',
    () async {
      final initial = _progress(positionSeconds: 60);
      final fixture = await _Fixture.create(initialProgress: initial);
      addTearDown(fixture.dispose);
      final session = fixture.session(initialProgress: initial);

      await Future.wait([
        session.save(const Duration(seconds: 90), const Duration(minutes: 10)),
        session.save(const Duration(seconds: 95), const Duration(minutes: 10)),
      ]);
      await Future.wait([session.finish(), session.finish()]);

      expect(fixture.repository.homeCalls, 2);
      expect(fixture.repository.continueWatchingCalls, 2);
    },
  );
}

class _Fixture {
  _Fixture(this.repository, this.container);

  static Future<_Fixture> create({
    ContinueWatchingItem? initialProgress,
  }) async {
    final repository = FakeDiscoveryRepository();
    if (initialProgress != null) repository.progressItems.add(initialProgress);
    final container = ProviderContainer(
      overrides: [discoveryRepositoryProvider.overrideWithValue(repository)],
    );
    await Future.wait([
      container.read(homeDiscoveryProvider.future),
      container.read(continueWatchingControllerProvider.future),
    ]);
    return _Fixture(repository, container);
  }

  final FakeDiscoveryRepository repository;
  final ProviderContainer container;

  HomeDiscovery get home => container.read(homeDiscoveryProvider).requireValue;

  PagedDiscoveryState<ContinueWatchingItem> get continueWatching =>
      container.read(continueWatchingControllerProvider).requireValue;

  DiscoveryPlaybackProgressSession session({
    ContinueWatchingItem? initialProgress,
  }) => DiscoveryPlaybackProgressSession(
    initialProgress: initialProgress,
    confirmedSave: (position, duration) => repository.saveProgress(
      testDiscoveryMovie.id,
      position: position,
      duration: duration,
    ),
    mergeConfirmedProgress: (progress) {
      container
          .read(homeDiscoveryProvider.notifier)
          .applyConfirmedProgress(progress);
      container
          .read(continueWatchingControllerProvider.notifier)
          .applyConfirmedProgress(progress);
    },
    backgroundReconcile: () => Future.wait([
      container.read(homeDiscoveryProvider.notifier).reconcile(),
      container.read(continueWatchingControllerProvider.notifier).reconcile(),
    ]),
  );

  void dispose() => container.dispose();
}

ContinueWatchingItem _progress({required int positionSeconds}) =>
    ContinueWatchingItem(
      id: 'progress-${testDiscoveryMovie.id}',
      title: testDiscoveryMovie,
      positionSeconds: positionSeconds,
      durationSeconds: 600,
      completed: positionSeconds / 600 >= 0.9,
      lastWatchedAt: DateTime.utc(2026, 8, 31, 12),
    );
