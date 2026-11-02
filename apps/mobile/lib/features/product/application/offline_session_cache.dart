import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/domain/auth_models.dart';
import '../../profile/domain/viewing_profile.dart';
import 'local_preferences.dart';

class OfflineSessionSnapshot {
  const OfflineSessionSnapshot({
    required this.firebaseUid,
    required this.user,
    this.profile,
  });

  final String firebaseUid;
  final AuthUser user;
  final ViewingProfile? profile;

  OfflineSessionSnapshot copyWith({ViewingProfile? profile}) =>
      OfflineSessionSnapshot(
        firebaseUid: firebaseUid,
        user: user,
        profile: profile ?? this.profile,
      );
}

abstract interface class OfflineSessionCache {
  Future<OfflineSessionSnapshot?> read();
  Future<void> saveIdentity({
    required String firebaseUid,
    required AuthUser user,
  });
  Future<void> saveProfile({
    required String firebaseUid,
    required ViewingProfile profile,
  });
  Future<void> clear();
}

class LocalPreferenceOfflineSessionCache implements OfflineSessionCache {
  LocalPreferenceOfflineSessionCache(this._store);

  static const _key = 'offline.session.v1';
  final LocalPreferenceStore _store;
  Future<void> _pending = Future<void>.value();

  // Identity refresh, profile confirmation and sign-out must not overwrite
  // one another with snapshots read before a newer operation completed.
  Future<T> _serialize<T>(Future<T> Function() operation) {
    final result = _pending.then((_) => operation());
    _pending = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  @override
  Future<OfflineSessionSnapshot?> read() => _serialize(_readSnapshot);

  Future<OfflineSessionSnapshot?> _readSnapshot() async {
    try {
      final raw = await _store.getString(_key);
      if (raw == null || raw.isEmpty) return null;
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final userJson = json['user'] as Map<String, dynamic>;
      final profileJson = json['profile'];
      return OfflineSessionSnapshot(
        firebaseUid: json['firebaseUid'] as String,
        user: AuthUser.fromJson(userJson),
        profile: profileJson is Map<String, dynamic>
            ? ViewingProfile.fromJson(profileJson)
            : null,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> saveIdentity({
    required String firebaseUid,
    required AuthUser user,
  }) => _serialize(() async {
    final existing = await _readSnapshot();
    await _write(
      OfflineSessionSnapshot(
        firebaseUid: firebaseUid,
        user: user,
        profile:
            existing?.firebaseUid == firebaseUid && existing?.user.id == user.id
            ? existing?.profile
            : null,
      ),
    );
  });

  @override
  Future<void> saveProfile({
    required String firebaseUid,
    required ViewingProfile profile,
  }) => _serialize(() async {
    final existing = await _readSnapshot();
    if (existing == null || existing.firebaseUid != firebaseUid) return;
    await _write(existing.copyWith(profile: profile));
  });

  @override
  Future<void> clear() => _serialize(() async {
    try {
      await _store.setString(_key, '');
    } catch (_) {
      // Cache persistence must never block normal authentication.
    }
  });

  Future<void> _write(OfflineSessionSnapshot snapshot) async {
    try {
      await _store.setString(
        _key,
        jsonEncode({
          'firebaseUid': snapshot.firebaseUid,
          'user': {
            'id': snapshot.user.id,
            'displayName': snapshot.user.displayName,
            'email': snapshot.user.email,
          },
          'profile': switch (snapshot.profile) {
            null => null,
            final profile => {
              'id': profile.id,
              'name': profile.name,
              'publicProfileId': profile.publicProfileId,
              'avatarKey': _safeAvatar(profile.avatarKey),
              'bio': profile.bio,
            },
          },
        }),
      );
    } catch (_) {
      // The cache contains convenience metadata only. Online authentication
      // remains valid when local persistence is temporarily unavailable.
    }
  }
}

String? _safeAvatar(String? value) {
  final uri = value == null ? null : Uri.tryParse(value);
  if (uri == null ||
      uri.scheme != 'https' ||
      !uri.hasAuthority ||
      uri.userInfo.isNotEmpty ||
      uri.fragment.isNotEmpty ||
      uri.queryParameters.keys.any((key) => key != 'v') ||
      (uri.queryParameters['v'] != null &&
          !RegExp(r'^\d{1,10}$').hasMatch(uri.queryParameters['v']!)) ||
      !RegExp(
        r'/profile-avatars/[a-fA-F0-9-]{36}\.(png|jpg|webp)$',
      ).hasMatch(uri.path)) {
    return null;
  }
  return value;
}

final offlineSessionCacheProvider = Provider<OfflineSessionCache>(
  (ref) => LocalPreferenceOfflineSessionCache(
    ref.watch(localPreferenceStoreProvider),
  ),
);
