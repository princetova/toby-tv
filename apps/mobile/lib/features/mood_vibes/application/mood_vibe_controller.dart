import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../../catalogue/domain/catalogue_models.dart';
import '../data/mood_vibe_repository.dart';
import '../domain/mood_vibe_models.dart';

final moodVibeRepositoryProvider = Provider<MoodVibeRepository>((ref) {
  return HttpMoodVibeRepository(
    ref.watch(authApiClientProvider),
    ref.watch(firebaseAuthGatewayProvider),
  );
});

final moodVibeVocabularyProvider = FutureProvider.autoDispose
    .family<List<MoodVibe>, String>((ref, ownerKey) {
      return ref.watch(moodVibeRepositoryProvider).enabledVocabulary();
    });

class MoodVibeResultsKey {
  const MoodVibeResultsKey({required this.ownerKey, required this.vibeId});

  final String ownerKey;
  final String vibeId;

  @override
  bool operator ==(Object other) =>
      other is MoodVibeResultsKey &&
      other.ownerKey == ownerKey &&
      other.vibeId == vibeId;

  @override
  int get hashCode => Object.hash(ownerKey, vibeId);
}

class MoodVibeResultsState {
  const MoodVibeResultsState({
    this.vibe,
    this.items = const [],
    this.nextCursor,
    this.loading = false,
    this.loadingMore = false,
    this.error,
  });

  final MoodVibe? vibe;
  final List<CatalogueTitle> items;
  final String? nextCursor;
  final bool loading;
  final bool loadingMore;
  final String? error;

  MoodVibeResultsState copyWith({
    MoodVibe? vibe,
    List<CatalogueTitle>? items,
    String? nextCursor,
    bool clearCursor = false,
    bool? loading,
    bool? loadingMore,
    String? error,
    bool clearError = false,
  }) => MoodVibeResultsState(
    vibe: vibe ?? this.vibe,
    items: items ?? this.items,
    nextCursor: clearCursor ? null : nextCursor ?? this.nextCursor,
    loading: loading ?? this.loading,
    loadingMore: loadingMore ?? this.loadingMore,
    error: clearError ? null : error ?? this.error,
  );
}

final moodVibeResultsProvider = NotifierProvider.autoDispose
    .family<
      MoodVibeResultsController,
      MoodVibeResultsState,
      MoodVibeResultsKey
    >(MoodVibeResultsController.new);

class MoodVibeResultsController extends Notifier<MoodVibeResultsState> {
  MoodVibeResultsController(this.key);

  final MoodVibeResultsKey key;
  Future<void>? _activeRequest;
  var _generation = 0;

  @override
  MoodVibeResultsState build() {
    ref.onDispose(() => _generation++);
    unawaited(_loadInitial());
    return const MoodVibeResultsState(loading: true);
  }

  Future<void> retry() {
    if (_activeRequest != null) return _activeRequest!;
    state = state.copyWith(loading: true, clearError: true);
    return _loadInitial();
  }

  Future<void> loadMore() {
    final cursor = state.nextCursor;
    if (cursor == null || state.loading || state.loadingMore) {
      return Future.value();
    }
    final active = _activeRequest;
    if (active != null) return active;
    final generation = _generation;
    state = state.copyWith(loadingMore: true, clearError: true);
    late final Future<void> request;
    request =
        (() async {
          try {
            final page = await ref
                .read(moodVibeRepositoryProvider)
                .titles(key.vibeId, cursor: cursor);
            if (!ref.mounted || generation != _generation) return;
            final byId = <String, CatalogueTitle>{
              for (final item in state.items) item.id: item,
              for (final item in page.items) item.id: item,
            };
            state = MoodVibeResultsState(
              vibe: page.vibe,
              items: byId.values.toList(growable: false),
              nextCursor: page.nextCursor,
            );
          } catch (_) {
            if (!ref.mounted || generation != _generation) return;
            state = state.copyWith(
              loadingMore: false,
              error: 'Couldn’t load more titles. Try again.',
            );
          }
        })().whenComplete(() {
          if (identical(_activeRequest, request)) _activeRequest = null;
        });
    _activeRequest = request;
    return request;
  }

  Future<void> _loadInitial() {
    final active = _activeRequest;
    if (active != null) return active;
    final generation = ++_generation;
    late final Future<void> request;
    request =
        (() async {
          try {
            final page = await ref
                .read(moodVibeRepositoryProvider)
                .titles(key.vibeId);
            if (!ref.mounted || generation != _generation) return;
            state = MoodVibeResultsState(
              vibe: page.vibe,
              items: page.items,
              nextCursor: page.nextCursor,
            );
          } catch (_) {
            if (!ref.mounted || generation != _generation) return;
            state = const MoodVibeResultsState(
              error: 'This Mood & Vibe is unavailable right now.',
            );
          }
        })().whenComplete(() {
          if (identical(_activeRequest, request)) _activeRequest = null;
        });
    _activeRequest = request;
    return request;
  }
}
