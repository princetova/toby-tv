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
      await cache.write(_home());
      final repository = FakeDiscoveryRepository()..failHome = true;
      final container = ProviderContainer(
        overrides: [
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
