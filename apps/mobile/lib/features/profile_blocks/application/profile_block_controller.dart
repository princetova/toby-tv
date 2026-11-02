import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../../chat_requests/application/chat_request_controller.dart';
import '../../notifications/application/notification_controller.dart';
import '../../profile/application/viewing_profile_controller.dart';
import '../data/profile_block_repository.dart';
import '../domain/profile_block_models.dart';

final profileBlocksOwnerProvider = Provider<String?>((ref) {
  final account = ref.watch(
    authControllerProvider.select(
      (state) =>
          state.value?.isAuthenticated == true ? state.value?.user?.id : null,
    ),
  );
  final profile = ref.watch(
    viewingProfileControllerProvider.select((state) => state.value?.id),
  );
  return account == null || profile == null ? null : '$account:$profile';
});

final profileBlocksNotificationOwnerProvider = Provider<String?>((ref) {
  return ref.watch(
    viewingProfileControllerProvider.select((state) => state.value?.id),
  );
});

final profileBlockRepositoryProvider = Provider<ProfileBlockRepository>(
  (ref) => HttpProfileBlockRepository(
    ref.watch(authApiClientProvider),
    ref.watch(firebaseAuthGatewayProvider),
  ),
);

final profileBlocksProvider =
    NotifierProvider.autoDispose<ProfileBlockController, ProfileBlockState>(
      ProfileBlockController.new,
    );

class ProfileBlockState {
  const ProfileBlockState({
    this.items = const [],
    this.nextCursor,
    this.loaded = false,
    this.loading = false,
    this.loadingMore = false,
    this.mutating = const {},
    this.error,
  });

  final List<BlockedProfile> items;
  final String? nextCursor;
  final bool loaded;
  final bool loading;
  final bool loadingMore;
  final Set<String> mutating;
  final String? error;

  ProfileBlockState copyWith({
    List<BlockedProfile>? items,
    String? nextCursor,
    bool clearCursor = false,
    bool? loaded,
    bool? loading,
    bool? loadingMore,
    Set<String>? mutating,
    String? error,
    bool clearError = false,
  }) => ProfileBlockState(
    items: items ?? this.items,
    nextCursor: clearCursor ? null : nextCursor ?? this.nextCursor,
    loaded: loaded ?? this.loaded,
    loading: loading ?? this.loading,
    loadingMore: loadingMore ?? this.loadingMore,
    mutating: mutating ?? this.mutating,
    error: clearError ? null : error ?? this.error,
  );
}

class ProfileBlockController extends Notifier<ProfileBlockState> {
  ProfileBlockRepository? _repository;
  String? _owner;
  String? _notificationOwner;
  var _generation = 0;
  Future<void>? _refreshRequest;
  Future<void>? _moreRequest;
  final _mutations = <String, Future<bool>>{};

  @override
  ProfileBlockState build() {
    _owner = ref.watch(profileBlocksOwnerProvider);
    _notificationOwner = ref.watch(profileBlocksNotificationOwnerProvider);
    _generation++;
    _refreshRequest = null;
    _moreRequest = null;
    _mutations.clear();
    _repository = _owner == null
        ? null
        : ref.read(profileBlockRepositoryProvider);
    ref.onDispose(() => _generation++);
    return const ProfileBlockState();
  }

  Future<void> refresh() => _refreshRequest ??= _load(
    false,
  ).whenComplete(() => _refreshRequest = null);

  Future<void> loadMore() =>
      _moreRequest ??= _load(true).whenComplete(() => _moreRequest = null);

  Future<void> _load(bool more) async {
    if (more && (state.loading || state.nextCursor == null)) return;
    final generation = _generation;
    final cursor = more ? state.nextCursor : null;
    state = state.copyWith(loading: !more, loadingMore: more, clearError: true);
    try {
      final repository = _repository;
      if (repository == null) throw StateError('No active profile');
      final page = await repository.list(cursor: cursor);
      if (!_current(generation)) return;
      final byId = <String, BlockedProfile>{
        if (more)
          for (final item in state.items) item.publicProfileId: item,
        for (final item in page.items) item.publicProfileId: item,
      };
      state = state.copyWith(
        items: byId.values.toList(growable: false),
        nextCursor: page.nextCursor,
        clearCursor: page.nextCursor == null,
        loaded: true,
        loading: false,
        loadingMore: false,
      );
    } catch (_) {
      if (_current(generation)) {
        state = state.copyWith(
          loaded: state.loaded,
          loading: false,
          loadingMore: false,
          error: 'Blocked viewers could not be loaded. Try again.',
        );
      }
    }
  }

  Future<bool> block(BlockedProfile profile) => _deduplicate(
    profile.publicProfileId,
    () async {
      final generation = _generation;
      _setMutating(profile.publicProfileId, true);
      try {
        final repository = _repository;
        if (repository == null) throw StateError('No active profile');
        final relationship = await repository.block(profile.publicProfileId);
        if (!_current(generation)) return false;
        if (state.loaded) {
          state = state.copyWith(
            items: [
              profile,
              for (final item in state.items)
                if (item.publicProfileId != profile.publicProfileId) item,
            ],
            clearError: true,
          );
        }
        ref
            .read(chatRequestsProvider.notifier)
            .applyServerRelationship(relationship);
        final owner = _notificationOwner;
        if (owner != null) {
          ref
              .read(notificationCenterProvider(owner).notifier)
              .reconcileRestrictedActor(profile.publicProfileId);
        }
        return true;
      } catch (_) {
        if (_current(generation)) {
          state = state.copyWith(
            error: 'This viewer could not be blocked. Try again.',
          );
        }
        return false;
      } finally {
        if (_current(generation)) _setMutating(profile.publicProfileId, false);
      }
    },
  );

  Future<bool> unblock(String publicProfileId) =>
      _deduplicate(publicProfileId, () async {
        final generation = _generation;
        _setMutating(publicProfileId, true);
        try {
          final repository = _repository;
          if (repository == null) throw StateError('No active profile');
          final relationship = await repository.unblock(publicProfileId);
          if (!_current(generation)) return false;
          state = state.copyWith(
            items: state.items
                .where((item) => item.publicProfileId != publicProfileId)
                .toList(growable: false),
            clearError: true,
          );
          ref
              .read(chatRequestsProvider.notifier)
              .applyServerRelationship(relationship);
          return true;
        } catch (_) {
          if (_current(generation)) {
            state = state.copyWith(
              error: 'This viewer could not be unblocked. Try again.',
            );
          }
          return false;
        } finally {
          if (_current(generation)) _setMutating(publicProfileId, false);
        }
      });

  Future<bool> _deduplicate(
    String publicProfileId,
    Future<bool> Function() action,
  ) {
    final current = _mutations[publicProfileId];
    if (current != null) return current;
    late final Future<bool> operation;
    operation = action().whenComplete(() {
      if (identical(_mutations[publicProfileId], operation)) {
        _mutations.remove(publicProfileId);
      }
    });
    return _mutations[publicProfileId] = operation;
  }

  void _setMutating(String publicProfileId, bool value) {
    final next = {...state.mutating};
    value ? next.add(publicProfileId) : next.remove(publicProfileId);
    state = state.copyWith(mutating: next);
  }

  bool _current(int generation) => ref.mounted && generation == _generation;
}
