import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../../auth/domain/auth_models.dart';
import '../data/viewing_profile_repository.dart';
import '../domain/viewing_profile.dart';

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

  @override
  Future<ViewingProfile> build() async {
    _repository = ref.read(viewingProfileRepositoryProvider);
    try {
      return await _repository.get();
    } on AuthApiException catch (error) {
      if (error.code != 'VIEWING_PROFILE_NOT_FOUND') rethrow;
      final auth = await ref.read(authControllerProvider.future);
      final name = auth.user?.displayName.trim();
      if (name == null || name.isEmpty) {
        throw const AuthApiException(
          code: 'PROFILE_NAME_REQUIRED',
          message: 'Your account name is unavailable. Try signing in again.',
        );
      }
      try {
        return await _repository.create(name: name);
      } on AuthApiException catch (createError) {
        if (createError.code == 'VIEWING_PROFILE_ALREADY_EXISTS') {
          return _repository.get();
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
    final normalized = name.trim();
    if (normalized.isEmpty || normalized.runes.length > 80) {
      throw const AuthApiException(
        code: 'INVALID_PROFILE_NAME',
        message: 'Profile name must contain between 1 and 80 characters.',
      );
    }
    final updated = await _repository.update(name: normalized);
    state = AsyncData(updated);
    return updated;
  }
}
