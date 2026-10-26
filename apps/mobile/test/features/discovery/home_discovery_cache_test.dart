import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/features/discovery/application/discovery_controller.dart';
import 'package:toby_tv/features/discovery/application/home_discovery_cache.dart';
import 'package:toby_tv/features/discovery/domain/discovery_models.dart';
import 'package:toby_tv/features/product/application/local_preferences.dart';

import 'discovery_test_repository.dart';

void main() {
  test(
    'returns cached Home while a refresh failure happens in the background',
    () async {
      final preferences = _MemoryPreferences();
      final cache = HomeDiscoveryCache(preferences);
      await cache.write(_home(), ownerKey: 'account-a');
      final repository = FakeDiscoveryRepository()..failHome = true;
      final container = ProviderContainer(
        overrides: [
          homeDiscoveryOwnerProvider.overrideWithValue('account-a'),
          localPreferenceStoreProvider.overrideWithValue(preferences),
          discoveryRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);

      final value = await container.read(homeDiscoveryProvider.future);
      expect(value.featured?.id, testDiscoveryMovie.id);

      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(homeDiscoveryProvider).value?.featured?.id,
        testDiscoveryMovie.id,
      );
      expect(repository.homeCalls, 1);
    },
  );

  test(
    'does not restore another account\'s personalized Home snapshot',
    () async {
      final preferences = _MemoryPreferences();
      final cache = HomeDiscoveryCache(preferences);
      await cache.write(_home(), ownerKey: 'account-a');

      expect(await cache.read(ownerKey: 'account-a'), isNotNull);
      expect(await cache.read(ownerKey: 'account-b'), isNull);
    },
  );

  test('switching owners replaces the in-memory Home snapshot', () async {
    final preferences = _MemoryPreferences();
    final cache = HomeDiscoveryCache(preferences);
    await cache.write(_home(), ownerKey: 'account-a');
    await cache.write(_seriesHome(), ownerKey: 'account-b');
    final oldOwnerRefresh = Completer<void>();
    final newOwnerRefresh = Completer<void>();
    final oldOwnerRepository = FakeDiscoveryRepository(
      homeGate: oldOwnerRefresh,
    );
    final newOwnerRepository = FakeDiscoveryRepository(
      homeGate: newOwnerRefresh,
      titles: const [testDiscoverySeries],
    );
    final container = ProviderContainer(
      overrides: [
        homeDiscoveryOwnerProvider.overrideWithValue('account-a'),
        localPreferenceStoreProvider.overrideWithValue(preferences),
        discoveryRepositoryProvider.overrideWithValue(oldOwnerRepository),
      ],
    );
    addTearDown(container.dispose);

    expect(
      (await container.read(homeDiscoveryProvider.future)).featured?.id,
      testDiscoveryMovie.id,
    );

    container.updateOverrides([
      homeDiscoveryOwnerProvider.overrideWithValue('account-b'),
      localPreferenceStoreProvider.overrideWithValue(preferences),
      discoveryRepositoryProvider.overrideWithValue(newOwnerRepository),
    ]);

    expect(
      (await container.read(homeDiscoveryProvider.future)).featured?.id,
      testDiscoverySeries.id,
    );

    oldOwnerRefresh.complete();
    await Future<void>.delayed(Duration.zero);
    expect(
      container.read(homeDiscoveryProvider).value?.featured?.id,
      testDiscoverySeries.id,
    );

    newOwnerRefresh.complete();
  });
}

HomeDiscovery _home() => const HomeDiscovery(
  featured: testDiscoveryMovie,
  continueWatching: [],
  rails: [
    DiscoveryRail(
      key: 'recently-added',
      title: 'Recently Added',
      items: [testDiscoveryMovie],
    ),
  ],
);

HomeDiscovery _seriesHome() => const HomeDiscovery(
  featured: testDiscoverySeries,
  continueWatching: [],
  rails: [
    DiscoveryRail(
      key: 'recently-added',
      title: 'Recently Added',
      items: [testDiscoverySeries],
    ),
  ],
);

class _MemoryPreferences implements LocalPreferenceStore {
  final values = <String, Object>{};

  @override
  Future<bool?> getBool(String key) async => values[key] as bool?;

  @override
  Future<String?> getString(String key) async => values[key] as String?;

  @override
  Future<Set<String>> getStringSet(String key) async {
    final value = values[key];
    return value is Set<String> ? {...value} : <String>{};
  }

  @override
  Future<void> setBool(String key, bool value) async => values[key] = value;

  @override
  Future<void> setString(String key, String value) async => values[key] = value;

  @override
  Future<void> setStringSet(String key, Set<String> value) async =>
      values[key] = {...value};
}
