import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract interface class LocalPreferenceStore {
  Future<bool?> getBool(String key);
  Future<String?> getString(String key);
  Future<Set<String>> getStringSet(String key);
  Future<void> setBool(String key, bool value);
  Future<void> setString(String key, String value);
  Future<void> setStringSet(String key, Set<String> value);
}

class SharedPreferenceStore implements LocalPreferenceStore {
  Future<SharedPreferences> get _preferences => SharedPreferences.getInstance();

  @override
  Future<bool?> getBool(String key) async => (await _preferences).getBool(key);

  @override
  Future<String?> getString(String key) async =>
      (await _preferences).getString(key);

  @override
  Future<Set<String>> getStringSet(String key) async =>
      (await _preferences).getStringList(key)?.toSet() ?? <String>{};

  @override
  Future<void> setBool(String key, bool value) async {
    await (await _preferences).setBool(key, value);
  }

  @override
  Future<void> setString(String key, String value) async {
    await (await _preferences).setString(key, value);
  }

  @override
  Future<void> setStringSet(String key, Set<String> value) async {
    final sorted = value.toList()..sort();
    await (await _preferences).setStringList(key, sorted);
  }
}

final localPreferenceStoreProvider = Provider<LocalPreferenceStore>(
  (_) => SharedPreferenceStore(),
);
