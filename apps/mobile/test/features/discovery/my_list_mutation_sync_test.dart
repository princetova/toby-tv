import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/features/discovery/application/discovery_controller.dart';

import 'discovery_test_repository.dart';

void main() {
  test(
    'Home add updates active Home and My List before one reconciliation',
    () async {
      final repository = FakeDiscoveryRepository();
      final container = _container(repository);
      addTearDown(container.dispose);

      final initialHome = await container.read(homeDiscoveryProvider.future);
      await container.read(myListControllerProvider.future);
      final unrelatedRail = initialHome.rails.singleWhere(
        (rail) => rail.key == 'recently-added',
      );
      final reconciliationGate = Completer<void>();
      repository.myListGate = reconciliationGate;

      await container
          .read(homeDiscoveryProvider.notifier)
          .toggleMyList(testDiscoveryMovie);

      final home = container.read(homeDiscoveryProvider).requireValue;
      final myList = container.read(myListControllerProvider).requireValue;
      expect(home.containsInMyList(testDiscoveryMovie.id), isTrue);
      expect(
        myList.items.map((item) => item.title.id),
        contains(testDiscoveryMovie.id),
      );
      expect(
        identical(
          unrelatedRail,
          home.rails.singleWhere((rail) => rail.key == 'recently-added'),
        ),
        isTrue,
      );
      expect(repository.addMyListCalls, 1);
      expect(repository.homeCalls, 1);
      expect(repository.myListRequestCalls, 2);

      final reconciliation = container
          .read(myListControllerProvider.notifier)
          .reconcile();
      container.read(myListControllerProvider.notifier).reconcileInBackground();
      expect(repository.myListRequestCalls, 2);
      reconciliationGate.complete();
      await reconciliation;
      await Future<void>.delayed(Duration.zero);
      expect(repository.myListRequestCalls, 2);
    },
  );

  test(
    'My List remove updates active My List and Home without Home reload',
    () async {
      final repository = FakeDiscoveryRepository()
        ..savedIds.add(testDiscoveryMovie.id);
      final container = _container(repository);
      addTearDown(container.dispose);

      await container.read(homeDiscoveryProvider.future);
      await container.read(myListControllerProvider.future);
      final reconciliationGate = Completer<void>();
      repository.myListGate = reconciliationGate;

      await container
          .read(myListControllerProvider.notifier)
          .remove(testDiscoveryMovie);

      expect(
        container
            .read(homeDiscoveryProvider)
            .requireValue
            .containsInMyList(testDiscoveryMovie.id),
        isFalse,
      );
      expect(
        container.read(myListControllerProvider).requireValue.items,
        isEmpty,
      );
      expect(repository.removeMyListCalls, 1);
      expect(repository.homeCalls, 1);
      expect(repository.myListRequestCalls, 2);

      final reconciliation = container
          .read(myListControllerProvider.notifier)
          .reconcile();
      reconciliationGate.complete();
      await reconciliation;
      expect(repository.homeCalls, 1);
    },
  );

  test('Home mutation does not initialize a hidden My List provider', () async {
    final repository = FakeDiscoveryRepository();
    final container = _container(repository);
    addTearDown(container.dispose);

    await container.read(homeDiscoveryProvider.future);
    expect(container.exists(myListControllerProvider), isFalse);

    await container
        .read(homeDiscoveryProvider.notifier)
        .toggleMyList(testDiscoveryMovie);

    expect(repository.myListRequestCalls, 0);
    expect(container.exists(myListControllerProvider), isFalse);
    expect(
      container
          .read(homeDiscoveryProvider)
          .requireValue
          .containsInMyList(testDiscoveryMovie.id),
      isTrue,
    );
  });

  test('rapid duplicate Home actions share one confirmed mutation', () async {
    final mutationGate = Completer<void>();
    final repository = FakeDiscoveryRepository()
      ..myListMutationGate = mutationGate;
    final container = _container(repository);
    addTearDown(container.dispose);

    await container.read(homeDiscoveryProvider.future);
    final controller = container.read(homeDiscoveryProvider.notifier);
    final first = controller.toggleMyList(testDiscoveryMovie);
    final second = controller.toggleMyList(testDiscoveryMovie);

    expect(repository.addMyListCalls, 1);
    expect(identical(first, second), isTrue);
    mutationGate.complete();
    await Future.wait([first, second]);

    expect(repository.addMyListCalls, 1);
    expect(repository.myListRequestCalls, 0);
    expect(
      container
          .read(homeDiscoveryProvider)
          .requireValue
          .containsInMyList(testDiscoveryMovie.id),
      isTrue,
    );
  });

  test('failed mutation leaves both presentations unchanged', () async {
    final repository = FakeDiscoveryRepository();
    final container = _container(repository);
    addTearDown(container.dispose);

    await container.read(homeDiscoveryProvider.future);
    await container.read(myListControllerProvider.future);
    repository.failMyListMutation = true;

    await expectLater(
      container
          .read(homeDiscoveryProvider.notifier)
          .toggleMyList(testDiscoveryMovie),
      throwsStateError,
    );

    expect(
      container
          .read(homeDiscoveryProvider)
          .requireValue
          .containsInMyList(testDiscoveryMovie.id),
      isFalse,
    );
    expect(
      container.read(myListControllerProvider).requireValue.items,
      isEmpty,
    );
    expect(repository.homeCalls, 1);
    expect(repository.myListRequestCalls, 1);
  });

  test('failed reconciliation preserves the confirmed local state', () async {
    final repository = FakeDiscoveryRepository();
    final container = _container(repository);
    addTearDown(container.dispose);

    await container.read(homeDiscoveryProvider.future);
    await container.read(myListControllerProvider.future);
    repository.failMyList = true;

    await container
        .read(homeDiscoveryProvider.notifier)
        .toggleMyList(testDiscoveryMovie);
    await Future<void>.delayed(Duration.zero);

    expect(
      container
          .read(homeDiscoveryProvider)
          .requireValue
          .containsInMyList(testDiscoveryMovie.id),
      isTrue,
    );
    expect(
      container
          .read(myListControllerProvider)
          .requireValue
          .items
          .single
          .title
          .id,
      testDiscoveryMovie.id,
    );
    expect(container.read(myListControllerProvider).hasError, isFalse);
    expect(repository.homeCalls, 1);
    expect(repository.myListRequestCalls, 2);
  });

  test(
    'successful reconciliation applies canonical membership to both states',
    () async {
      final repository = FakeDiscoveryRepository();
      final container = _container(repository);
      addTearDown(container.dispose);

      await container.read(homeDiscoveryProvider.future);
      await container.read(myListControllerProvider.future);
      final reconciliationGate = Completer<void>();
      repository.myListGate = reconciliationGate;

      await container
          .read(homeDiscoveryProvider.notifier)
          .toggleMyList(testDiscoveryMovie);
      repository.savedIds.clear();
      final reconciliation = container
          .read(myListControllerProvider.notifier)
          .reconcile();
      reconciliationGate.complete();
      await reconciliation;

      expect(
        container
            .read(homeDiscoveryProvider)
            .requireValue
            .containsInMyList(testDiscoveryMovie.id),
        isFalse,
      );
      expect(
        container.read(myListControllerProvider).requireValue.items,
        isEmpty,
      );
    },
  );
}

ProviderContainer _container(FakeDiscoveryRepository repository) =>
    ProviderContainer(
      overrides: [discoveryRepositoryProvider.overrideWithValue(repository)],
    );
