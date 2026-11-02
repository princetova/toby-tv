import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';
import 'package:toby_tv/features/product/application/local_preferences.dart';
import 'package:toby_tv/features/product/application/offline_session_cache.dart';
import 'package:toby_tv/features/profile/domain/viewing_profile.dart';

void main() {
  test(
    'overlapping auth refresh cannot overwrite the newly confirmed identity',
    () async {
      final preferences = _GatedPreferences();
      final cache = LocalPreferenceOfflineSessionCache(preferences);
      const user = AuthUser(
        id: 'a',
        displayName: 'Account name',
        email: 'fixture@example.test',
      );
      const latest = ViewingProfile(
        id: 'profile-a',
        name: 'Latest name',
        bio: 'Latest bio',
        avatarKey:
            'https://cdn.example.test/profile-avatars/11111111-1111-4111-8111-111111111111.webp',
      );
      await cache.saveIdentity(firebaseUid: 'fixture-a', user: user);
      await cache.saveProfile(
        firebaseUid: 'fixture-a',
        profile: const ViewingProfile(id: 'profile-a', name: 'Old name'),
      );
      preferences.pauseNext = true;
      final refresh = cache.saveIdentity(firebaseUid: 'fixture-a', user: user);
      await preferences.entered.future;
      final edit = cache.saveProfile(firebaseUid: 'fixture-a', profile: latest);
      await Future<void>.delayed(Duration.zero);
      preferences.release.complete();
      await Future.wait([refresh, edit]);
      final restored = await LocalPreferenceOfflineSessionCache(
        preferences,
      ).read();
      expect(restored?.profile?.name, latest.name);
      expect(restored?.profile?.bio, latest.bio);
      expect(restored?.profile?.avatarKey, latest.avatarKey);
    },
  );
  test(
    'a changed account for the same Firebase identity never inherits its old profile',
    () async {
      final cache = LocalPreferenceOfflineSessionCache(_MemoryPreferences());
      await cache.saveIdentity(
        firebaseUid: 'fixture',
        user: const AuthUser(
          id: 'old-account',
          displayName: 'Old',
          email: 'fixture@example.test',
        ),
      );
      await cache.saveProfile(
        firebaseUid: 'fixture',
        profile: const ViewingProfile(id: 'old-profile', name: 'Old identity'),
      );
      await cache.saveIdentity(
        firebaseUid: 'fixture',
        user: const AuthUser(
          id: 'new-account',
          displayName: 'New',
          email: 'fixture@example.test',
        ),
      );
      expect((await cache.read())?.profile, isNull);
    },
  );
  test(
    'queued sign-out wins over an earlier profile save and another owner stays isolated',
    () async {
      final cache = LocalPreferenceOfflineSessionCache(_MemoryPreferences());
      await cache.saveIdentity(
        firebaseUid: 'a',
        user: const AuthUser(
          id: 'a',
          displayName: 'A',
          email: 'a@example.test',
        ),
      );
      await Future.wait([
        cache.saveProfile(
          firebaseUid: 'a',
          profile: const ViewingProfile(id: 'profile-a', name: 'A'),
        ),
        cache.clear(),
      ]);
      expect(await cache.read(), isNull);
      await cache.saveIdentity(
        firebaseUid: 'b',
        user: const AuthUser(
          id: 'b',
          displayName: 'B',
          email: 'b@example.test',
        ),
      );
      await cache.saveProfile(
        firebaseUid: 'a',
        profile: const ViewingProfile(id: 'profile-a', name: 'A'),
      );
      expect((await cache.read())?.profile, isNull);
    },
  );
  test(
    'confirmed public identity survives restart without persisting upload secrets',
    () async {
      final preferences = _MemoryPreferences();
      final cache = LocalPreferenceOfflineSessionCache(preferences);
      await cache.saveIdentity(
        firebaseUid: 'fixture-owner',
        user: const AuthUser(
          id: 'account',
          displayName: 'Viewer',
          email: 'viewer@example.test',
        ),
      );
      const reference =
          'https://cdn.example.test/profile-avatars/11111111-1111-4111-8111-111111111111.png?v=1';
      await cache.saveProfile(
        firebaseUid: 'fixture-owner',
        profile: const ViewingProfile(
          id: 'profile',
          publicProfileId: 'public',
          name: 'New name',
          bio: 'New bio',
          avatarKey: reference,
        ),
      );
      final restored = await LocalPreferenceOfflineSessionCache(
        preferences,
      ).read();
      expect(restored?.profile?.avatarKey, reference);
      expect(restored?.profile?.publicProfileId, 'public');
      expect(restored?.profile?.name, 'New name');
      expect(restored?.profile?.bio, 'New bio');
      await cache.saveProfile(
        firebaseUid: 'fixture-owner',
        profile: const ViewingProfile(
          id: 'profile',
          name: 'New name',
          avatarKey: '$reference&token=not-a-real-token',
        ),
      );
      expect((await cache.read())?.profile?.avatarKey, isNull);
      expect(preferences.strings.values.single, isNot(contains('token=')));
      await cache.saveIdentity(
        firebaseUid: 'different-owner',
        user: const AuthUser(
          id: 'different',
          displayName: 'Other',
          email: 'other@example.test',
        ),
      );
      expect((await cache.read())?.profile, isNull);
    },
  );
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

class _GatedPreferences extends _MemoryPreferences {
  bool pauseNext = false;
  final entered = Completer<void>();
  final release = Completer<void>();
  @override
  Future<void> setString(String key, String value) async {
    if (pauseNext) {
      pauseNext = false;
      entered.complete();
      await release.future;
    }
    await super.setString(key, value);
  }
}
