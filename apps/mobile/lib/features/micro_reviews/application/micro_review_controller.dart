import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../../profile/application/viewing_profile_controller.dart';
import '../data/micro_review_repository.dart';
import '../domain/micro_review_models.dart';

final microReviewRepositoryProvider = Provider<MicroReviewRepository>(
  (ref) => HttpMicroReviewRepository(
    ref.watch(authApiClientProvider),
    ref.watch(firebaseAuthGatewayProvider),
  ),
);

final microReviewOwnerProvider = Provider<String?>((ref) {
  final accountId = ref.watch(
    authControllerProvider.select((state) => state.value?.user?.id),
  );
  final profileId = ref.watch(
    viewingProfileControllerProvider.select((state) => state.value?.id),
  );
  return accountId == null || profileId == null
      ? null
      : '$accountId:$profileId';
});

class MovieMicroReviewKey {
  const MovieMicroReviewKey({required this.titleId, required this.ownerKey});

  final String titleId;
  final String ownerKey;

  @override
  bool operator ==(Object other) =>
      other is MovieMicroReviewKey &&
      other.titleId == titleId &&
      other.ownerKey == ownerKey;

  @override
  int get hashCode => Object.hash(titleId, ownerKey);
}

final movieMicroReviewProvider = AsyncNotifierProvider.autoDispose
    .family<
      MovieMicroReviewController,
      MovieMicroReviewSummary,
      MovieMicroReviewKey
    >(MovieMicroReviewController.new);

class MovieMicroReviewController
    extends AsyncNotifier<MovieMicroReviewSummary> {
  MovieMicroReviewController(this.key);

  final MovieMicroReviewKey key;
  String get titleId => key.titleId;
  Future<void>? _mutation;
  var _generation = 0;

  @override
  Future<MovieMicroReviewSummary> build() async {
    final generation = ++_generation;
    ref.onDispose(() => _generation++);
    final result = await ref
        .read(microReviewRepositoryProvider)
        .summary(titleId);
    if (generation != _generation) return result;
    return result;
  }

  Future<void> retry() async {
    ref.invalidateSelf();
    await future;
  }

  Future<void> replace(Set<String> tagIds) {
    final active = _mutation;
    if (active != null) return active;
    final generation = _generation;
    late final Future<void> operation;
    operation =
        (() async {
          final confirmed = await ref
              .read(microReviewRepositoryProvider)
              .replace(titleId, tagIds);
          if (!ref.mounted || generation != _generation) return;
          state = AsyncData(confirmed);
        })().whenComplete(() {
          if (identical(_mutation, operation)) _mutation = null;
        });
    _mutation = operation;
    return operation;
  }
}

class EpisodeMicroReviewKey {
  const EpisodeMicroReviewKey({required this.episodeId, required this.ownerKey});

  final String episodeId;
  final String ownerKey;

  @override
  bool operator ==(Object other) =>
      other is EpisodeMicroReviewKey &&
      other.episodeId == episodeId &&
      other.ownerKey == ownerKey;

  @override
  int get hashCode => Object.hash(episodeId, ownerKey);
}

final episodeMicroReviewProvider = AsyncNotifierProvider.autoDispose
    .family<
      EpisodeMicroReviewController,
      MovieMicroReviewSummary,
      EpisodeMicroReviewKey
    >(EpisodeMicroReviewController.new);

class EpisodeMicroReviewController
    extends AsyncNotifier<MovieMicroReviewSummary> {
  EpisodeMicroReviewController(this.key);

  final EpisodeMicroReviewKey key;
  Future<void>? _mutation;
  var _generation = 0;

  @override
  Future<MovieMicroReviewSummary> build() async {
    final generation = ++_generation;
    ref.onDispose(() => _generation++);
    final result = await ref
        .read(microReviewRepositoryProvider)
        .episodeSummary(key.episodeId);
    if (generation != _generation) return result;
    return result;
  }

  Future<void> retry() async {
    ref.invalidateSelf();
    await future;
  }

  Future<void> replace(Set<String> tagIds) {
    final active = _mutation;
    if (active != null) return active;
    final generation = _generation;
    late final Future<void> operation;
    operation = (() async {
      final confirmed = await ref
          .read(microReviewRepositoryProvider)
          .replaceEpisode(key.episodeId, tagIds);
      if (!ref.mounted || generation != _generation) return;
      state = AsyncData(confirmed);
    })().whenComplete(() {
      if (identical(_mutation, operation)) _mutation = null;
    });
    _mutation = operation;
    return operation;
  }
}
