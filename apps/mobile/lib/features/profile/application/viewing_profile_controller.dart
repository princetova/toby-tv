import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../../auth/domain/auth_models.dart';
import '../../product/application/offline_session_cache.dart';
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
  late final ViewingProfileRepository _repository;
  late final OfflineSessionCache _offlineCache;

  @override
  Future<ViewingProfile> build() async {
    _repository = ref.read(viewingProfileRepositoryProvider);
    _offlineCache = ref.read(offlineSessionCacheProvider);
    final auth = await ref.read(authControllerProvider.future);
    if (auth.isOffline) {
      return _readCachedProfile(auth);
    }
    try {
      final profile = await _repository.get();
      await _cacheProfile(auth, profile);
      return profile;
    } on AuthApiException catch (error) {
      if (_isNetworkFailure(error)) {
        return _readCachedProfile(auth);
      }
      if (error.code != 'VIEWING_PROFILE_NOT_FOUND') rethrow;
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
        return profile;
      } on AuthApiException catch (createError) {
        if (createError.code == 'VIEWING_PROFILE_ALREADY_EXISTS') {
          final profile = await _repository.get();
          await _cacheProfile(auth, profile);
          return profile;
        }
        if (_isNetworkFailure(createError)) {
          return _readCachedProfile(auth);
        }
        rethrow;
      }
    }
  }

  Future<void> retry() async {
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
    final updated = await _repository.update(
      name: normalized,
      bio: normalizedBio == null || normalizedBio.isEmpty
          ? null
          : normalizedBio,
    );
    final auth = await ref.read(authControllerProvider.future);
    await _cacheProfile(auth, updated);
    state = AsyncData(updated);
    if (updated.publicProfileId case final publicProfileId?) {
      ref.invalidate(publicProfileProvider(publicProfileId));
    }
    return updated;
  }

  Future<ViewingProfile> _readCachedProfile(AuthState auth) async {
    final cached = await _offlineCache.read();
    if (auth.firebaseUid == null ||
        cached?.firebaseUid != auth.firebaseUid ||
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
    'NETWORK_TIMEOUT',
    'OFFLINE',
  }.contains(error.code);
}
