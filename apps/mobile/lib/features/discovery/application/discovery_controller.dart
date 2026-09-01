import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../../catalogue/domain/catalogue_models.dart';
import '../data/discovery_repository.dart';
import '../domain/discovery_models.dart';

final discoveryRepositoryProvider = Provider<DiscoveryRepository>(
  (ref) => HttpDiscoveryRepository(
    ref.watch(authApiClientProvider),
    ref.watch(firebaseAuthGatewayProvider),
  ),
);

final homeDiscoveryProvider =
    AsyncNotifierProvider<HomeDiscoveryController, HomeDiscovery>(
      HomeDiscoveryController.new,
    );

class HomeDiscoveryController extends AsyncNotifier<HomeDiscovery> {
  late DiscoveryRepository _repository;
  Future<HomeDiscovery>? _activeHomeRequest;

  @override
  Future<HomeDiscovery> build() async {
    _repository = ref.read(discoveryRepositoryProvider);
    return _loadHome();
  }

  Future<void> retry() async {
    final previous = state.value;
    if (previous == null) state = const AsyncLoading();
    try {
      state = AsyncData(await _loadHome());
    } catch (error, stackTrace) {
      state = previous == null
          ? AsyncError(error, stackTrace)
          : AsyncData(previous);
    }
  }

  Future<void> reconcile() => retry();

  void applyConfirmedProgress(ContinueWatchingItem progress) {
    final current = state.value;
    if (current == null) return;
    state = AsyncData(
      HomeDiscovery(
        featured: current.featured,
        continueWatching: _mergeConfirmedProgress(
          current.continueWatching,
          progress,
        ),
        rails: current.rails,
      ),
    );
  }

  Future<HomeDiscovery> _loadHome() {
    final active = _activeHomeRequest;
    if (active != null) return active;

    late final Future<HomeDiscovery> request;
    request = _repository.home().whenComplete(() {
      if (identical(_activeHomeRequest, request)) {
        _activeHomeRequest = null;
      }
    });
    _activeHomeRequest = request;
    return request;
  }

  Future<void> toggleMyList(CatalogueTitle title) async {
    final current = state.value;
    if (current == null) return;
    final isSaved = current.containsInMyList(title.id);
    if (isSaved) {
      await _repository.removeFromMyList(title.id);
    } else {
      await _repository.addToMyList(title.id);
    }
    ref.invalidate(myListControllerProvider);
    state = await AsyncValue.guard(_repository.home);
  }
}

class SearchState {
  const SearchState({
    required this.query,
    required this.items,
    this.kind,
    this.nextCursor,
    this.isLoadingMore = false,
  });

  const SearchState.initial()
    : query = '',
      items = const [],
      kind = null,
      nextCursor = null,
      isLoadingMore = false;

  final String query;
  final CatalogueKind? kind;
  final List<CatalogueTitle> items;
  final String? nextCursor;
  final bool isLoadingMore;

  SearchState copyWith({
    List<CatalogueTitle>? items,
    String? nextCursor,
    bool clearCursor = false,
    bool? isLoadingMore,
  }) => SearchState(
    query: query,
    kind: kind,
    items: items ?? this.items,
    nextCursor: clearCursor ? null : nextCursor ?? this.nextCursor,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
  );
}

final catalogueSearchProvider =
    AsyncNotifierProvider<CatalogueSearchController, SearchState>(
      CatalogueSearchController.new,
    );

class CatalogueSearchController extends AsyncNotifier<SearchState> {
  late DiscoveryRepository _repository;

  @override
  Future<SearchState> build() async {
    _repository = ref.read(discoveryRepositoryProvider);
    return const SearchState.initial();
  }

  Future<void> search(String query, {CatalogueKind? kind}) async {
    final normalized = query.trim();
    if (normalized.isEmpty) {
      state = const AsyncData(SearchState.initial());
      return;
    }
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final page = await _repository.search(query: normalized, kind: kind);
      return SearchState(
        query: normalized,
        kind: kind,
        items: page.items,
        nextCursor: page.nextCursor,
      );
    });
  }

  Future<void> retry() async {
    final current = state.value;
    if (current == null || current.query.isEmpty) return;
    await search(current.query, kind: current.kind);
  }

  Future<void> loadMore() async {
    final current = state.value;
    if (current == null ||
        current.nextCursor == null ||
        current.isLoadingMore) {
      return;
    }
    state = AsyncData(current.copyWith(isLoadingMore: true));
    try {
      final page = await _repository.search(
        query: current.query,
        kind: current.kind,
        cursor: current.nextCursor,
      );
      state = AsyncData(
        current.copyWith(
          items: [...current.items, ...page.items],
          nextCursor: page.nextCursor,
          clearCursor: page.nextCursor == null,
          isLoadingMore: false,
        ),
      );
    } catch (_) {
      state = AsyncData(current.copyWith(isLoadingMore: false));
      rethrow;
    }
  }
}

class PagedDiscoveryState<T> {
  const PagedDiscoveryState({
    required this.items,
    this.nextCursor,
    this.isLoadingMore = false,
  });

  final List<T> items;
  final String? nextCursor;
  final bool isLoadingMore;

  PagedDiscoveryState<T> copyWith({
    List<T>? items,
    String? nextCursor,
    bool clearCursor = false,
    bool? isLoadingMore,
  }) => PagedDiscoveryState(
    items: items ?? this.items,
    nextCursor: clearCursor ? null : nextCursor ?? this.nextCursor,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
  );
}

final myListControllerProvider =
    AsyncNotifierProvider<MyListController, PagedDiscoveryState<MyListItem>>(
      MyListController.new,
    );

class MyListController extends AsyncNotifier<PagedDiscoveryState<MyListItem>> {
  late DiscoveryRepository _repository;

  @override
  Future<PagedDiscoveryState<MyListItem>> build() async {
    _repository = ref.read(discoveryRepositoryProvider);
    return _load();
  }

  Future<PagedDiscoveryState<MyListItem>> _load() async {
    final page = await _repository.myList();
    return PagedDiscoveryState(items: page.items, nextCursor: page.nextCursor);
  }

  Future<void> retry() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(_load);
  }

  Future<void> remove(CatalogueTitle title) async {
    await _repository.removeFromMyList(title.id);
    state = AsyncData(
      PagedDiscoveryState(
        items:
            state.value?.items
                .where((item) => item.title.id != title.id)
                .toList(growable: false) ??
            const [],
        nextCursor: state.value?.nextCursor,
      ),
    );
    ref.invalidate(homeDiscoveryProvider);
  }

  Future<void> loadMore() async {
    final current = state.value;
    if (current == null ||
        current.nextCursor == null ||
        current.isLoadingMore) {
      return;
    }
    state = AsyncData(current.copyWith(isLoadingMore: true));
    try {
      final page = await _repository.myList(cursor: current.nextCursor);
      state = AsyncData(
        current.copyWith(
          items: [...current.items, ...page.items],
          nextCursor: page.nextCursor,
          clearCursor: page.nextCursor == null,
          isLoadingMore: false,
        ),
      );
    } catch (_) {
      state = AsyncData(current.copyWith(isLoadingMore: false));
      rethrow;
    }
  }
}

final continueWatchingControllerProvider =
    AsyncNotifierProvider<
      ContinueWatchingController,
      PagedDiscoveryState<ContinueWatchingItem>
    >(ContinueWatchingController.new);

class ContinueWatchingController
    extends AsyncNotifier<PagedDiscoveryState<ContinueWatchingItem>> {
  late DiscoveryRepository _repository;
  Future<PagedDiscoveryState<ContinueWatchingItem>>? _activeRequest;

  @override
  Future<PagedDiscoveryState<ContinueWatchingItem>> build() async {
    _repository = ref.read(discoveryRepositoryProvider);
    return _load();
  }

  Future<PagedDiscoveryState<ContinueWatchingItem>> _load() {
    final active = _activeRequest;
    if (active != null) return active;

    late final Future<PagedDiscoveryState<ContinueWatchingItem>> request;
    request = _repository
        .continueWatching()
        .then(
          (page) => PagedDiscoveryState(
            items: page.items,
            nextCursor: page.nextCursor,
          ),
        )
        .whenComplete(() {
          if (identical(_activeRequest, request)) _activeRequest = null;
        });
    _activeRequest = request;
    return request;
  }

  Future<void> retry() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(_load);
  }

  Future<void> reconcile() async {
    final previous = state.value;
    try {
      state = AsyncData(await _load());
    } catch (error, stackTrace) {
      state = previous == null
          ? AsyncError(error, stackTrace)
          : AsyncData(previous);
    }
  }

  void applyConfirmedProgress(ContinueWatchingItem progress) {
    final current = state.value;
    if (current == null) return;
    state = AsyncData(
      current.copyWith(items: _mergeConfirmedProgress(current.items, progress)),
    );
  }

  Future<void> remove(String progressId) async {
    await _repository.removeProgress(progressId);
    state = AsyncData(
      PagedDiscoveryState(
        items:
            state.value?.items
                .where((item) => item.id != progressId)
                .toList(growable: false) ??
            const [],
        nextCursor: state.value?.nextCursor,
      ),
    );
    ref.invalidate(homeDiscoveryProvider);
  }

  Future<void> loadMore() async {
    final current = state.value;
    if (current == null ||
        current.nextCursor == null ||
        current.isLoadingMore) {
      return;
    }
    state = AsyncData(current.copyWith(isLoadingMore: true));
    try {
      final page = await _repository.continueWatching(
        cursor: current.nextCursor,
      );
      state = AsyncData(
        current.copyWith(
          items: [...current.items, ...page.items],
          nextCursor: page.nextCursor,
          clearCursor: page.nextCursor == null,
          isLoadingMore: false,
        ),
      );
    } catch (_) {
      state = AsyncData(current.copyWith(isLoadingMore: false));
      rethrow;
    }
  }
}

typedef ConfirmedProgressSave =
    Future<ContinueWatchingItem> Function(Duration position, Duration duration);

const _materialProgressDeltaSeconds = 5;

class DiscoveryPlaybackProgressSession {
  DiscoveryPlaybackProgressSession({
    required this.confirmedSave,
    required this.mergeConfirmedProgress,
    required this.backgroundReconcile,
    this.initialProgress,
  });

  final ConfirmedProgressSave confirmedSave;
  final void Function(ContinueWatchingItem progress) mergeConfirmedProgress;
  final Future<void> Function() backgroundReconcile;
  ContinueWatchingItem? initialProgress;
  final Set<Future<void>> _activeSaves = {};
  Future<void>? _finishFuture;
  var _presentationChanged = false;

  void setInitialProgress(ContinueWatchingItem? progress) {
    initialProgress ??= progress;
  }

  Future<void> save(Duration position, Duration duration) {
    late final Future<void> operation;
    operation = confirmedSave(position, duration)
        .then((confirmed) {
          _presentationChanged |= _materiallyChangesPresentation(
            initialProgress,
            confirmed,
          );
          mergeConfirmedProgress(confirmed);
        })
        .whenComplete(() => _activeSaves.remove(operation));
    _activeSaves.add(operation);
    return operation;
  }

  Future<void> finish() => _finishFuture ??= _finish();

  Future<void> _finish() async {
    await Future<void>.delayed(Duration.zero);
    while (true) {
      final pending = _activeSaves.toList(growable: false);
      await Future.wait(
        pending.map((save) async {
          try {
            await save;
          } catch (_) {
            // Playback remains usable when progress synchronization fails.
          }
        }),
      );
      await Future<void>.delayed(Duration.zero);
      if (_activeSaves.isEmpty) break;
    }
    if (_presentationChanged) await backgroundReconcile();
  }
}

List<ContinueWatchingItem> _mergeConfirmedProgress(
  List<ContinueWatchingItem> current,
  ContinueWatchingItem confirmed,
) {
  final merged = current
      .where((item) => !_sameProgressContent(item, confirmed))
      .toList(growable: true);
  if (_qualifiesForContinueWatching(confirmed)) merged.add(confirmed);
  merged.sort((left, right) {
    final watched = right.lastWatchedAt.compareTo(left.lastWatchedAt);
    return watched != 0 ? watched : left.id.compareTo(right.id);
  });
  return List.unmodifiable(merged);
}

bool _materiallyChangesPresentation(
  ContinueWatchingItem? previous,
  ContinueWatchingItem confirmed,
) {
  if (confirmed.completed) return previous?.completed != true;
  final previouslyVisible =
      previous != null && _qualifiesForContinueWatching(previous);
  final nowVisible = _qualifiesForContinueWatching(confirmed);
  if (previouslyVisible != nowVisible) return true;
  if (!nowVisible) return false;
  return previous == null ||
      (previous.positionSeconds - confirmed.positionSeconds).abs() >=
          _materialProgressDeltaSeconds ||
      previous.durationSeconds != confirmed.durationSeconds ||
      previous.completed != confirmed.completed;
}

bool _qualifiesForContinueWatching(ContinueWatchingItem progress) =>
    !progress.completed && progress.position > continueWatchingMinimumPosition;

bool _sameProgressContent(
  ContinueWatchingItem left,
  ContinueWatchingItem right,
) =>
    left.id == right.id ||
    (left.title.id == right.title.id && left.episode?.id == right.episode?.id);
