import 'dart:async';
import 'dart:developer' as developer;
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../../auth/domain/auth_models.dart';
import '../../product/application/offline_session_cache.dart';
import '../../product/application/connectivity_status.dart';
import '../data/profile_avatar_upload.dart';
import '../data/viewing_profile_repository.dart';
import '../domain/viewing_profile.dart';
import 'public_profile_controller.dart';

final viewingProfileRepositoryProvider = Provider<ViewingProfileRepository>(
  (ref) => HttpViewingProfileRepository(
    ref.watch(authApiClientProvider),
    ref.watch(firebaseAuthGatewayProvider),
  ),
);

final viewingProfileControllerProvider =
    AsyncNotifierProvider<ViewingProfileController, ViewingProfile>(
      ViewingProfileController.new,
    );

class ViewingProfileController extends AsyncNotifier<ViewingProfile> {
  late ViewingProfileRepository _repository;
  late OfflineSessionCache _offlineCache;
  Future<void>? _refreshing;
  Future<ViewingProfile>? _avatarMutation;
  AuthState? _observedAuthOwner;
  var _generation = 0;

  @override
  Future<ViewingProfile> build() async {
    _repository = ref.read(viewingProfileRepositoryProvider);
    _offlineCache = ref.read(offlineSessionCacheProvider);
    _observedAuthOwner ??= ref.read(authControllerProvider).value;
    ref.onDispose(() => _generation++);
    ref.listen(authControllerProvider, (_, next) {
      final after = next.value;
      if (after == null) return;
      final before = _observedAuthOwner;
      _observedAuthOwner = after;
      if (before == null) return;
      if (!_sameOwner(before, after)) {
        _generation++;
        ref.invalidateSelf();
      } else if (before.isOffline && !after.isOffline) {
        unawaited(refreshPresentation());
      }
    });
    ref.listen(onlineStatusProvider, (previous, next) {
      if (previous?.value == false && next.value == true) {
        if (ref.read(authControllerProvider).value?.isOffline == true) {
          // Profile Entry can reconnect before the shell's offline banner mounts.
          unawaited(
            ref.read(authControllerProvider.notifier).revalidateOnlineSession(),
          );
        } else {
          unawaited(refreshPresentation());
        }
      }
    });
    final auth = await ref.read(authControllerProvider.future);
    _observedAuthOwner = auth;
    if (auth.user == null) {
      throw const AuthApiException(
        code: 'AUTH_REQUIRED',
        message: 'Sign in to view your profile.',
      );
    }
    _authLog('profile/session sync started');
    if (auth.isOffline) {
      final profile = await _readCachedProfile(auth);
      _authLog('profile/session sync success');
      return profile;
    }
    final cached = await _offlineCache.read();
    if (auth.firebaseUid != null &&
        cached?.firebaseUid == auth.firebaseUid &&
        cached?.user.id == auth.user?.id &&
        cached?.profile != null) {
      unawaited(
        Future<void>(() async {
          if (ref.mounted) await refreshPresentation();
        }),
      );
      _authLog('profile/session sync success');
      return cached!.profile!;
    }
    try {
      final profile = await _repository.get();
      await _cacheProfile(auth, profile);
      _authLog('profile/session sync success');
      return profile;
    } on AuthApiException catch (error) {
      if (error.statusCode == 401) {
        _authLog('failure phase=profile_session_sync; type=unauthorized');
        await ref.read(authControllerProvider.notifier).signOut();
        rethrow;
      }
      if (_isNetworkFailure(error)) {
        try {
          final profile = await _readCachedProfile(auth);
          _authLog('profile/session sync success');
          return profile;
        } catch (cacheError) {
          _authLog(
            'failure phase=profile_session_sync; type=${_failureType(cacheError)}',
          );
          rethrow;
        }
      }
      if (error.code != 'VIEWING_PROFILE_NOT_FOUND') {
        _authLog(
          'failure phase=profile_session_sync; type=${_failureType(error)}',
        );
        rethrow;
      }
      final name = auth.user?.displayName.trim();
      if (name == null || name.isEmpty) {
        throw const AuthApiException(
          code: 'PROFILE_NAME_REQUIRED',
          message: 'Your account name is unavailable. Try signing in again.',
        );
      }
      try {
        final profile = await _repository.create(name: name);
        await _cacheProfile(auth, profile);
        _authLog('profile/session sync success');
        return profile;
      } on AuthApiException catch (createError) {
        if (createError.code == 'VIEWING_PROFILE_ALREADY_EXISTS') {
          final profile = await _repository.get();
          await _cacheProfile(auth, profile);
          _authLog('profile/session sync success');
          return profile;
        }
        if (_isNetworkFailure(createError)) {
          try {
            final profile = await _readCachedProfile(auth);
            _authLog('profile/session sync success');
            return profile;
          } catch (cacheError) {
            _authLog(
              'failure phase=profile_session_sync; type=${_failureType(cacheError)}',
            );
            rethrow;
          }
        }
        _authLog(
          'failure phase=profile_session_sync; type=${_failureType(createError)}',
        );
        rethrow;
      }
    }
  }

  Future<void> retry() async {
    if (state.hasValue) return refreshPresentation();
    ref.invalidateSelf();
    await future;
  }

  Future<ViewingProfile> updateName(String name) async {
    return updateProfile(name: name, bio: state.value?.bio);
  }

  Future<ViewingProfile> updateProfile({
    required String name,
    required String? bio,
  }) async {
    final normalized = name.trim();
    if (normalized.isEmpty || normalized.runes.length > 80) {
      throw const AuthApiException(
        code: 'INVALID_PROFILE_NAME',
        message: 'Profile name must contain between 1 and 80 characters.',
      );
    }
    final normalizedBio = bio?.trim();
    if (normalizedBio != null && normalizedBio.runes.length > 200) {
      throw const AuthApiException(
        code: 'INVALID_PROFILE_BIO',
        message: 'Profile bio must contain 200 characters or fewer.',
      );
    }
    final auth = await ref.read(authControllerProvider.future);
    _requireOnline(auth);
    _generation++;
    final updated = await _repository.update(
      name: normalized,
      bio: normalizedBio == null || normalizedBio.isEmpty
          ? null
          : normalizedBio,
    );
    return _acceptUpdate(auth, updated);
  }

  Future<ViewingProfile> _acceptUpdate(
    AuthState auth,
    ViewingProfile updated,
  ) async {
    if (!ref.mounted ||
        !_sameOwner(auth, ref.read(authControllerProvider).value) ||
        (state.value != null && state.value!.id != updated.id)) {
      throw const AuthApiException(
        code: 'PROFILE_CHANGED',
        message: 'Your session changed. Open your profile again.',
      );
    }
    _generation++;
    await _cacheProfile(auth, updated);
    if (!ref.mounted ||
        !_sameOwner(auth, ref.read(authControllerProvider).value)) {
      throw const AuthApiException(
        code: 'PROFILE_CHANGED',
        message: 'Your session changed. Open your profile again.',
      );
    }
    state = AsyncData(updated);
    if (updated.publicProfileId case final publicProfileId?) {
      ref.invalidate(publicProfileProvider(publicProfileId));
    }
    return updated;
  }

  Future<ViewingProfile> uploadAvatar(Uint8List bytes) => _changeAvatar(
    () => ref.read(profileAvatarRepositoryProvider).upload(bytes),
  );

  Future<ViewingProfile> removeAvatar() =>
      _changeAvatar(() => ref.read(profileAvatarRepositoryProvider).remove());

  Future<ViewingProfile> _changeAvatar(
    Future<ViewingProfile> Function() action,
  ) {
    return _avatarMutation ??= (() async {
      try {
        final auth = await ref.read(authControllerProvider.future);
        _requireOnline(auth);
        _generation++;
        return await _acceptUpdate(auth, await action());
      } finally {
        _avatarMutation = null;
      }
    })();
  }

  Future<void> refreshPresentation() {
    if (_refreshing case final pending?) return pending;
    final pending = _refreshPresentation();
    _refreshing = pending;
    return pending.whenComplete(() {
      if (identical(_refreshing, pending)) _refreshing = null;
    });
  }

  Future<void> _refreshPresentation() async {
    final generation = _generation;
    try {
      final auth = ref.read(authControllerProvider).value;
      if (auth == null ||
          auth.user == null ||
          auth.isOffline ||
          _avatarMutation != null) {
        return;
      }
      final updated = await _repository.get();
      if (!ref.mounted ||
          generation != _generation ||
          !_sameOwner(auth, ref.read(authControllerProvider).value)) {
        return;
      }
      await _cacheProfile(auth, updated);
      if (!ref.mounted || generation != _generation) return;
      final previous = state.value;
      state = AsyncData(updated);
      if (updated.publicProfileId case final id?) {
        if (previous?.name != updated.name ||
            previous?.avatarKey != updated.avatarKey ||
            previous?.bio != updated.bio) {
          ref.invalidate(publicProfileProvider(id));
        }
      }
    } on AuthApiException catch (error, stack) {
      if (!ref.mounted || generation != _generation) return;
      if (error.statusCode == 401) {
        _authLog('failure phase=profile_session_sync; type=unauthorized');
        await ref.read(authControllerProvider.notifier).signOut();
        return;
      }
      // Connectivity failures do not invalidate an existing offline identity.
      // Explicit server rejection must not indefinitely preserve stale identity.
      if (!state.hasValue || const [401, 403, 404].contains(error.statusCode)) {
        state = AsyncError(error, stack);
      }
    } catch (error, stack) {
      if (ref.mounted && generation == _generation && !state.hasValue) {
        state = AsyncError(error, stack);
      }
    }
  }

  void _requireOnline(AuthState auth) {
    if (auth.user == null || auth.isOffline) {
      throw const AuthApiException(
        code: 'OFFLINE',
        message: 'Connect to the internet to update your profile.',
      );
    }
  }

  bool _sameOwner(AuthState first, AuthState? second) =>
      second != null &&
      first.user?.id == second.user?.id &&
      first.firebaseUid == second.firebaseUid;

  Future<ViewingProfile> _readCachedProfile(AuthState auth) async {
    final cached = await _offlineCache.read();
    if (auth.firebaseUid == null ||
        cached?.firebaseUid != auth.firebaseUid ||
        cached?.user.id != auth.user?.id ||
        cached?.profile == null) {
      throw const AuthApiException(
        code: 'OFFLINE_PROFILE_UNAVAILABLE',
        message:
            'Your profile is not available offline yet. Connect to the internet and try again.',
      );
    }
    return cached!.profile!;
  }

  Future<void> _cacheProfile(AuthState auth, ViewingProfile profile) async {
    final firebaseUid = auth.firebaseUid;
    if (firebaseUid == null) return;
    await _offlineCache.saveProfile(firebaseUid: firebaseUid, profile: profile);
  }

  bool _isNetworkFailure(AuthApiException error) => const {
    'NETWORK_ERROR',
    'NETWORK_CONNECTION',
    'NETWORK_TIMEOUT',
    'OFFLINE',
  }.contains(error.code);

  String _failureType(Object error) {
    if (error is! AuthApiException) return 'unexpected';
    if (error.code == 'NETWORK_TIMEOUT') return 'timeout';
    if (error.code == 'NETWORK_CONNECTION' || error.code == 'NETWORK_ERROR') {
      return 'connection_failure';
    }
    if (error.code == 'INVALID_RESPONSE') return 'malformed_json';
    return switch (error.statusCode) {
      401 => 'unauthorized',
      403 => 'forbidden',
      429 => 'rate_limited',
      final status? when status >= 500 => 'server_error',
      _ => 'api_${error.code.toLowerCase()}',
    };
  }

  void _authLog(String message) {
    developer.log(message, name: 'TOBY TV auth');
  }
}
