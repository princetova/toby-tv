import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../../profile/application/viewing_profile_controller.dart';
import '../data/comment_repository.dart';
import '../domain/comment_models.dart';
import '../../social_media/domain/social_media_asset.dart';

final commentRepositoryProvider = Provider<CommentRepository>(
  (ref) => HttpCommentRepository(
    ref.watch(authApiClientProvider),
    ref.watch(firebaseAuthGatewayProvider),
  ),
);

final commentDraftOwnerProvider = Provider<String?>((ref) {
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

final movieCommentsProvider = AsyncNotifierProvider.autoDispose
    .family<MovieCommentsController, MovieCommentsState, CommentThreadKey>(
      MovieCommentsController.new,
    );

class CommentThreadKey {
  const CommentThreadKey({required this.contentId, required this.ownerKey});

  final String contentId;
  final String ownerKey;

  @override
  bool operator ==(Object other) =>
      other is CommentThreadKey &&
      other.contentId == contentId &&
      other.ownerKey == ownerKey;

  @override
  int get hashCode => Object.hash(contentId, ownerKey);
}

class CommentThreadState {
  const CommentThreadState({
    this.items = const [],
    this.nextCursor,
    this.isLoading = false,
    this.isLoadingMore = false,
    this.failed = false,
  });

  final List<MovieComment> items;
  final String? nextCursor;
  final bool isLoading;
  final bool isLoadingMore;
  final bool failed;

  CommentThreadState copyWith({
    List<MovieComment>? items,
    String? nextCursor,
    bool clearCursor = false,
    bool? isLoading,
    bool? isLoadingMore,
    bool? failed,
  }) => CommentThreadState(
    items: items ?? this.items,
    nextCursor: clearCursor ? null : nextCursor ?? this.nextCursor,
    isLoading: isLoading ?? this.isLoading,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    failed: failed ?? this.failed,
  );
}

class MovieCommentsState {
  const MovieCommentsState({
    required this.items,
    required this.sort,
    required this.totalCount,
    this.nextCursor,
    this.isRefreshing = false,
    this.refreshFailed = false,
    this.isLoadingMore = false,
    this.loadMoreFailed = false,
    this.threads = const {},
    this.pendingLikeIds = const {},
  });

  final List<MovieComment> items;
  final CommentSort sort;
  final int totalCount;
  final String? nextCursor;
  final bool isRefreshing;
  final bool refreshFailed;
  final bool isLoadingMore;
  final bool loadMoreFailed;
  final Map<String, CommentThreadState> threads;
  final Set<String> pendingLikeIds;

  MovieCommentsState copyWith({
    List<MovieComment>? items,
    CommentSort? sort,
    int? totalCount,
    String? nextCursor,
    bool clearCursor = false,
    bool? isRefreshing,
    bool? refreshFailed,
    bool? isLoadingMore,
    bool? loadMoreFailed,
    Map<String, CommentThreadState>? threads,
    Set<String>? pendingLikeIds,
  }) => MovieCommentsState(
    items: items ?? this.items,
    sort: sort ?? this.sort,
    totalCount: totalCount ?? this.totalCount,
    nextCursor: clearCursor ? null : nextCursor ?? this.nextCursor,
    isRefreshing: isRefreshing ?? this.isRefreshing,
    refreshFailed: refreshFailed ?? this.refreshFailed,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    loadMoreFailed: loadMoreFailed ?? this.loadMoreFailed,
    threads: threads ?? this.threads,
    pendingLikeIds: pendingLikeIds ?? this.pendingLikeIds,
  );
}

class MovieCommentsController extends AsyncNotifier<MovieCommentsState> {
  MovieCommentsController(this.key);

  final CommentThreadKey key;
  String get titleId => key.contentId;

  /// Episode threads share all comment mutations after creation, but their
  /// initial list and create calls must use the episode-specific endpoints.
  bool get isEpisodeThread => false;
  late CommentRepository _repository;
  final Map<String, Future<CommentPage>> _activePages = {};
  final Map<String, Future<void>> _activeMutations = {};
  final Map<String, Future<void>> _activeReplyLoads = {};
  Future<void>? _activePost;
  var _generation = 0;
  var _contextGeneration = 0;

  @override
  Future<MovieCommentsState> build() async {
    _contextGeneration++;
    _generation++;
    _activePages.clear();
    _activeMutations.clear();
    _activeReplyLoads.clear();
    _activePost = null;
    ref.onDispose(() => _contextGeneration++);
    _repository = ref.read(commentRepositoryProvider);
    final page = await _page(CommentSort.newest);
    return MovieCommentsState(
      items: page.items,
      sort: CommentSort.newest,
      totalCount: page.totalCount ?? page.items.length,
      nextCursor: page.nextCursor,
    );
  }

  Future<void> retry() async {
    final current = state.value;
    if (current == null) {
      state = const AsyncLoading();
      state = await AsyncValue.guard(build);
      return;
    }
    await switchSort(current.sort, force: true);
  }

  Future<void> switchSort(CommentSort sort, {bool force = false}) async {
    final current = state.value;
    if (current == null || (!force && current.sort == sort)) return;
    final contextGeneration = _contextGeneration;
    final generation = ++_generation;
    state = AsyncData(
      current.copyWith(sort: sort, isRefreshing: true, refreshFailed: false),
    );
    try {
      final page = await _page(sort);
      if (!_isCurrent(contextGeneration) || generation != _generation) return;
      final latest = state.value;
      if (latest == null || latest.sort != sort) return;
      state = AsyncData(
        latest.copyWith(
          items: page.items,
          totalCount: page.totalCount ?? page.items.length,
          nextCursor: page.nextCursor,
          clearCursor: page.nextCursor == null,
          isRefreshing: false,
          refreshFailed: false,
          isLoadingMore: false,
          loadMoreFailed: false,
        ),
      );
    } catch (_) {
      if (!_isCurrent(contextGeneration) || generation != _generation) return;
      final latest = state.value;
      if (latest == null) return;
      state = AsyncData(
        latest.copyWith(isRefreshing: false, refreshFailed: true),
      );
    }
  }

  Future<void> loadMore() async {
    final current = state.value;
    if (current == null ||
        current.nextCursor == null ||
        current.isLoadingMore) {
      return;
    }
    final sort = current.sort;
    final cursor = current.nextCursor!;
    final contextGeneration = _contextGeneration;
    state = AsyncData(
      current.copyWith(isLoadingMore: true, loadMoreFailed: false),
    );
    try {
      final page = await _page(sort, cursor: cursor);
      if (!_isCurrent(contextGeneration)) return;
      final latest = state.value;
      if (latest == null || latest.sort != sort) return;
      state = AsyncData(
        latest.copyWith(
          items: _merge(latest.items, page.items),
          nextCursor: page.nextCursor,
          clearCursor: page.nextCursor == null,
          isLoadingMore: false,
          loadMoreFailed: false,
        ),
      );
    } catch (_) {
      if (!_isCurrent(contextGeneration)) return;
      final latest = state.value;
      if (latest == null || latest.sort != sort) return;
      state = AsyncData(
        latest.copyWith(isLoadingMore: false, loadMoreFailed: true),
      );
    }
  }

  Future<void> post(String body, {SocialMediaAsset? media}) {
    final active = _activePost;
    if (active != null) return active;
    late final Future<void> operation;
    operation = _post(body, media).whenComplete(() {
      if (identical(_activePost, operation)) _activePost = null;
    });
    _activePost = operation;
    return operation;
  }

  Future<void> _post(String body, SocialMediaAsset? media) async {
    final contextGeneration = _contextGeneration;
    final confirmed = isEpisodeThread
        ? await _repository.createEpisode(titleId, body, media: media)
        : await _repository.create(titleId, body, media: media);
    if (!_isCurrent(contextGeneration)) return;
    final current = state.value;
    if (current == null) return;
    state = AsyncData(
      current.copyWith(
        items: _ordered(current.sort, _merge([confirmed], current.items)),
        totalCount: current.totalCount + 1,
      ),
    );
  }

  Future<void> reply(
    MovieComment root,
    String body, {
    SocialMediaAsset? media,
  }) => _mutation('reply:${root.id}', () async {
    final contextGeneration = _contextGeneration;
    final confirmed = await _repository.reply(root.id, body, media: media);
    if (!_isCurrent(contextGeneration)) return;
    final current = state.value;
    if (current == null) return;
    final currentRoot = current.items.firstWhere(
      (item) => item.id == root.id,
      orElse: () => root,
    );
    final thread = current.threads[root.id] ?? const CommentThreadState();
    final alreadyKnown = thread.items.any((item) => item.id == confirmed.id);
    state = AsyncData(
      current.copyWith(
        items: _ordered(
          current.sort,
          _replace(
            current.items,
            currentRoot.copyWith(
              replyCount: currentRoot.replyCount + (alreadyKnown ? 0 : 1),
            ),
          ),
        ),
        threads: {
          ...current.threads,
          root.id: thread.copyWith(
            items: _merge([confirmed], thread.items),
            isLoading: false,
            failed: false,
          ),
        },
      ),
    );
  });

  Future<void> toggleLike(MovieComment comment) {
    final key = 'like:${comment.id}';
    final active = _activeMutations[key];
    if (active != null) return active;
    final current = state.value;
    final previous = current == null ? null : _find(current, comment.id);
    if (current == null || previous == null) return Future.value();
    final liked = !previous.likedByViewer;
    final contextGeneration = _contextGeneration;
    final optimistic = previous.copyWith(
      likedByViewer: liked,
      likeCount: liked
          ? previous.likeCount + 1
          : previous.likeCount > 0
          ? previous.likeCount - 1
          : 0,
    );
    _applyLocally(
      optimistic,
      pendingLikeIds: {...current.pendingLikeIds, comment.id},
    );

    late final Future<void> operation;
    operation = _finishLike(previous, liked, contextGeneration).whenComplete(
      () {
        if (identical(_activeMutations[key], operation)) {
          _activeMutations.remove(key);
        }
      },
    );
    _activeMutations[key] = operation;
    return operation;
  }

  Future<void> _finishLike(
    MovieComment previous,
    bool liked,
    int contextGeneration,
  ) async {
    try {
      final confirmed = await _repository.setLiked(previous.id, liked: liked);
      if (!_isCurrent(contextGeneration)) return;
      _applyLocally(
        confirmed,
        pendingLikeIds: _withoutPendingLike(previous.id),
      );
    } catch (_) {
      if (_isCurrent(contextGeneration)) {
        _applyLocally(
          previous,
          pendingLikeIds: _withoutPendingLike(previous.id),
        );
      }
      rethrow;
    }
  }

  Future<void> edit(
    MovieComment comment,
    String body, {
    bool removeMedia = false,
  }) => _mutation('edit:${comment.id}', () async {
    final contextGeneration = _contextGeneration;
    final confirmed = await _repository.edit(
      comment.id,
      body,
      removeMedia: removeMedia,
    );
    if (_isCurrent(contextGeneration)) _applyConfirmed(confirmed);
  });

  Future<void> delete(MovieComment comment) =>
      _mutation('delete:${comment.id}', () async {
        final contextGeneration = _contextGeneration;
        final confirmed = await _repository.delete(comment.id);
        if (_isCurrent(contextGeneration)) _applyConfirmed(confirmed);
      });

  Future<void> report(MovieComment comment, CommentReportReason reason) =>
      _mutation(
        'report:${comment.id}',
        () => _repository.report(comment.id, reason),
      );

  Future<void> loadReplies(String rootId, {bool force = false}) {
    final active = _activeReplyLoads[rootId];
    if (active != null) return active;
    final existing = state.value?.threads[rootId];
    if (!force && existing != null && !existing.failed) {
      return Future.value();
    }
    late final Future<void> operation;
    operation = _loadReplies(rootId).whenComplete(() {
      if (identical(_activeReplyLoads[rootId], operation)) {
        _activeReplyLoads.remove(rootId);
      }
    });
    _activeReplyLoads[rootId] = operation;
    return operation;
  }

  Future<void> _loadReplies(String rootId) async {
    final contextGeneration = _contextGeneration;
    final current = state.value;
    if (current == null) return;
    final existing = current.threads[rootId] ?? const CommentThreadState();
    state = AsyncData(
      current.copyWith(
        threads: {
          ...current.threads,
          rootId: existing.copyWith(isLoading: true, failed: false),
        },
      ),
    );
    try {
      final page = await _repository.replies(rootId);
      if (!_isCurrent(contextGeneration)) return;
      final latest = state.value;
      if (latest == null) return;
      state = AsyncData(
        latest.copyWith(
          threads: {
            ...latest.threads,
            rootId: CommentThreadState(
              items: page.items,
              nextCursor: page.nextCursor,
            ),
          },
        ),
      );
    } catch (_) {
      if (!_isCurrent(contextGeneration)) return;
      final latest = state.value;
      if (latest == null) return;
      final retained = latest.threads[rootId] ?? existing;
      state = AsyncData(
        latest.copyWith(
          threads: {
            ...latest.threads,
            rootId: retained.copyWith(isLoading: false, failed: true),
          },
        ),
      );
    }
  }

  Future<void> loadMoreReplies(String rootId) async {
    final current = state.value;
    final thread = current?.threads[rootId];
    if (current == null ||
        thread == null ||
        thread.nextCursor == null ||
        thread.isLoadingMore) {
      return;
    }
    final cursor = thread.nextCursor!;
    final contextGeneration = _contextGeneration;
    state = AsyncData(
      current.copyWith(
        threads: {
          ...current.threads,
          rootId: thread.copyWith(isLoadingMore: true, failed: false),
        },
      ),
    );
    try {
      final page = await _repository.replies(rootId, cursor: cursor);
      if (!_isCurrent(contextGeneration)) return;
      final latest = state.value;
      final latestThread = latest?.threads[rootId];
      if (latest == null || latestThread == null) return;
      state = AsyncData(
        latest.copyWith(
          threads: {
            ...latest.threads,
            rootId: latestThread.copyWith(
              items: _merge(latestThread.items, page.items),
              nextCursor: page.nextCursor,
              clearCursor: page.nextCursor == null,
              isLoadingMore: false,
            ),
          },
        ),
      );
    } catch (_) {
      if (!_isCurrent(contextGeneration)) return;
      final latest = state.value;
      final latestThread = latest?.threads[rootId];
      if (latest == null || latestThread == null) return;
      state = AsyncData(
        latest.copyWith(
          threads: {
            ...latest.threads,
            rootId: latestThread.copyWith(isLoadingMore: false, failed: true),
          },
        ),
      );
    }
  }

  Future<void> _mutation(String key, Future<void> Function() action) {
    final active = _activeMutations[key];
    if (active != null) return active;
    late final Future<void> operation;
    operation = action().whenComplete(() {
      if (identical(_activeMutations[key], operation)) {
        _activeMutations.remove(key);
      }
    });
    _activeMutations[key] = operation;
    return operation;
  }

  void _applyConfirmed(MovieComment comment) {
    _applyLocally(comment);
  }

  void _applyLocally(MovieComment comment, {Set<String>? pendingLikeIds}) {
    final current = state.value;
    if (current == null) return;
    var threads = current.threads;
    for (final entry in current.threads.entries) {
      final items = _replace(entry.value.items, comment);
      if (identical(items, entry.value.items)) continue;
      threads = {...threads, entry.key: entry.value.copyWith(items: items)};
    }
    final rootItems = _replace(current.items, comment);
    state = AsyncData(
      current.copyWith(
        items: identical(rootItems, current.items)
            ? current.items
            : _ordered(current.sort, rootItems),
        threads: threads,
        pendingLikeIds: pendingLikeIds,
      ),
    );
  }

  Set<String> _withoutPendingLike(String commentId) {
    final current = state.value;
    if (current == null || !current.pendingLikeIds.contains(commentId)) {
      return current?.pendingLikeIds ?? const {};
    }
    return Set.unmodifiable({...current.pendingLikeIds}..remove(commentId));
  }

  Future<CommentPage> _page(CommentSort sort, {String? cursor}) {
    final key = '${sort.apiValue}|${cursor ?? 'first'}';
    final active = _activePages[key];
    if (active != null) return active;
    late final Future<CommentPage> request;
    request =
        (isEpisodeThread
                ? _repository.episodeComments(
                    titleId,
                    sort: sort,
                    cursor: cursor,
                  )
                : _repository.comments(titleId, sort: sort, cursor: cursor))
            .whenComplete(() {
              if (identical(_activePages[key], request)) {
                _activePages.remove(key);
              }
            });
    _activePages[key] = request;
    return request;
  }

  bool _isCurrent(int contextGeneration) =>
      ref.mounted && contextGeneration == _contextGeneration;
}

/// Uses the same comment state and global comment mutations as movies, while
/// routing only the episode-scoped list/create operations to their dedicated
/// API endpoints.
class EpisodeCommentsController extends MovieCommentsController {
  EpisodeCommentsController(super.key);

  @override
  bool get isEpisodeThread => true;
}

MovieComment? _find(MovieCommentsState state, String commentId) {
  for (final comment in state.items) {
    if (comment.id == commentId) return comment;
  }
  for (final thread in state.threads.values) {
    for (final comment in thread.items) {
      if (comment.id == commentId) return comment;
    }
  }
  return null;
}

List<MovieComment> _merge(
  Iterable<MovieComment> current,
  Iterable<MovieComment> incoming,
) {
  final byId = <String, MovieComment>{};
  for (final item in [...current, ...incoming]) {
    byId.putIfAbsent(item.id, () => item);
  }
  return List.unmodifiable(byId.values);
}

List<MovieComment> _replace(List<MovieComment> items, MovieComment updated) {
  final index = items.indexWhere((item) => item.id == updated.id);
  if (index == -1 || identical(items[index], updated)) return items;
  return List.unmodifiable([
    for (var position = 0; position < items.length; position++)
      position == index ? updated : items[position],
  ]);
}

List<MovieComment> _ordered(CommentSort sort, Iterable<MovieComment> comments) {
  final ordered = comments.toList(growable: false);
  ordered.sort((left, right) {
    if (sort == CommentSort.top) {
      final likes = right.likeCount.compareTo(left.likeCount);
      if (likes != 0) return likes;
      final replies = right.replyCount.compareTo(left.replyCount);
      if (replies != 0) return replies;
    }
    final created = right.createdAt.compareTo(left.createdAt);
    return created != 0 ? created : left.id.compareTo(right.id);
  });
  return List.unmodifiable(ordered);
}
