import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';
import 'package:toby_tv/features/product/application/local_preferences.dart';
import 'package:toby_tv/features/product/application/offline_session_cache.dart';
import 'package:toby_tv/features/profile/domain/viewing_profile.dart';

void main() {
  test(
    'offline cache persists only minimal non-secret shell metadata',
    () async {
      final preferences = _MemoryPreferences();
      final cache = LocalPreferenceOfflineSessionCache(preferences);
      await cache.saveIdentity(
        firebaseUid: 'firebase-user-1',
        user: const AuthUser(
          id: 'user-1',
          displayName: 'Toby Viewer',
          email: 'viewer@example.com',
        ),
      );
      await cache.saveProfile(
        firebaseUid: 'firebase-user-1',
        profile: const ViewingProfile(
          id: 'profile-1',
          name: 'Toby Viewer',
          avatarKey: 'https://media.example.test/private-avatar',
        ),
      );

      final restored = await cache.read();
      final serialized = preferences.strings.values.single;

      expect(restored?.firebaseUid, 'firebase-user-1');
      expect(restored?.profile?.name, 'Toby Viewer');
      expect(restored?.profile?.avatarKey, isNull);
      expect(serialized, isNot(contains('private-avatar')));
      expect(serialized, isNot(contains('bearer')));
      expect(serialized, isNot(contains('password')));
    },
  );
}

class _MemoryPreferences implements LocalPreferenceStore {
  final strings = <String, String>{};

  @override
  Future<bool?> getBool(String key) async => null;

  @override
  Future<String?> getString(String key) async => strings[key];

  @override
  Future<Set<String>> getStringSet(String key) async => <String>{};

  @override
  Future<void> setBool(String key, bool value) async {}

  @override
  Future<void> setString(String key, String value) async {
    strings[key] = value;
  }

  @override
  Future<void> setStringSet(String key, Set<String> value) async {}
}
