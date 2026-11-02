import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../data/public_profile_repository.dart';
import '../domain/public_profile.dart';

const publicProfileRetention = Duration(minutes: 2);

final publicProfileRepositoryProvider = Provider<PublicProfileRepository>(
  (ref) => HttpPublicProfileRepository(
    ref.watch(authApiClientProvider),
    ref.watch(firebaseAuthGatewayProvider),
  ),
);

final publicProfileProvider = AsyncNotifierProvider.autoDispose
    .family<PublicProfileController, PublicProfile, String>(
      PublicProfileController.new,
      retry: (_, _) => null,
    );

class PublicProfileController extends AsyncNotifier<PublicProfile> {
  PublicProfileController(this.publicProfileId);

  final String publicProfileId;
  late PublicProfileRepository _repository;

  @override
  Future<PublicProfile> build() async {
    _repository = ref.read(publicProfileRepositoryProvider);
    final retention = ref.keepAlive();
    final timer = Timer(publicProfileRetention, retention.close);
    ref.onDispose(timer.cancel);
    return _repository.get(publicProfileId);
  }

  Future<void> retry() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => _repository.get(publicProfileId));
  }
}
