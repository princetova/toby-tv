import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../../catalogue/domain/catalogue_models.dart';
import '../data/discovery_repository.dart';
import '../domain/discovery_models.dart';
import 'home_discovery_cache.dart';

final discoveryRepositoryProvider = Provider<DiscoveryRepository>(
  (ref) => HttpDiscoveryRepository(
    ref.watch(authApiClientProvider),
    ref.watch(firebaseAuthGatewayProvider),
  ),
);

/// Separates persisted and in-memory Home discovery state between accounts.
///
/// TOBY TV currently has one viewing profile per account, so the authenticated
/// account identity is the authoritative owner boundary for Home's personalized
/// Continue Watching and My List data.
final homeDiscoveryOwnerProvider = Provider<String?>((ref) {
  final auth = ref.watch(authControllerProvider.select((state) => state.value));
  if (auth?.isAuthenticated != true) return null;
  return auth!.firebaseUid ?? auth.user?.id;
});

final homeDiscoveryProvider =
    AsyncNotifierProvider<HomeDiscoveryController, HomeDiscovery>(
      HomeDiscoveryController.new,
      retry: (_, _) => null,
    );

/// Kept distinct from Home: Profile Entry has a narrow server contract for
/// the newest three eligible movies, rather than borrowing a mixed rail.
final profileEntryMoviesProvider = FutureProvider<List<CatalogueTitle>>(
  (ref) => ref.watch(discoveryRepositoryProvider).profileEntryMovies(),
);

const _homeContinueWatchingLimit = 10;

class HomeDiscoveryController extends AsyncNotifier<HomeDiscovery> {
  late DiscoveryRepository _repository;
  late HomeDiscoveryCache _cache;
  Future<HomeDiscovery>? _activeHomeRequest;
  String? _activeHomeRequestOwner;
  final Map<String, Future<void>> _activeMyListMutations = {};

  @override
  Future<HomeDiscovery> build() async {
    final ownerKey = ref.watch(homeDiscoveryOwnerProvider);
    _repository = ref.read(discoveryRepositoryProvider);
    _cache = ref.read(homeDiscoveryCacheProvider);
    final cached = await _cache.read(ownerKey: ownerKey);
    if (cached != null) {
      developer.log('cache hit=true', name: 'TOBY TV discovery');
      // Return usable Home content first. The refresh intentionally continues
      // in the background so a transient network timeout never replaces a
      // returning viewer's catalogue with the full-screen error state.
      unawaited(_refreshFromCached(cached, ownerKey: ownerKey));
      return cached;
    }
    developer.log('cache hit=false', name: 'TOBY TV discovery');
    try {
      return await _loadAndPersistHome(ownerKey: ownerKey);
    } catch (error) {
      _logHomeFailure(error, cacheAvailable: false);
      rethrow;
    }
  }

  Future<void> retry() => _refresh();

  /// Revalidates the shared discovery cache without replacing usable content
  /// with an error state. Profile Entry uses this before Home has opened.
  Future<void> refreshQuietly() => _refresh();

  Future<void> _refresh() async {
    final ownerKey = ref.read(homeDiscoveryOwnerProvider);
    final previous = state.value;
    if (previous == null) state = const AsyncLoading();
    try {
      final refreshed = await _loadAndPersistHome(ownerKey: ownerKey);
      if (!_isCurrentOwner(ownerKey)) return;
      state = AsyncData(refreshed);
    } catch (error, stackTrace) {
      if (!_isCurrentOwner(ownerKey)) return;
      _logHomeFailure(error, cacheAvailable: previous != null);
      state = previous == null
          ? AsyncError(error, stackTrace)
          : AsyncData(previous);
    }
  }

  Future<void> _refreshFromCached(
    HomeDiscovery cached, {
    required String? ownerKey,
  }) async {
    try {
      final refreshed = await _loadAndPersistHome(ownerKey: ownerKey);
      if (!_isCurrentOwner(ownerKey)) return;
      state = AsyncData(refreshed);
    } catch (error) {
      if (!_isCurrentOwner(ownerKey)) return;
      _logHomeFailure(error, cacheAvailable: true);
      // A persisted Home snapshot remains the user-visible source of truth
      // until a newer response has fully arrived.
      state = AsyncData(cached);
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
        ).take(_homeContinueWatchingLimit).toList(growable: false),
        rails: current.rails,
      ),
    );
  }

  void applyConfirmedProgressRemoval(String progressId) {
    final current = state.value;
    if (current == null) return;
    state = AsyncData(
      HomeDiscovery(
        featured: current.featured,
        continueWatching: current.continueWatching
            .where((item) => item.id != progressId)
            .toList(growable: false),
        rails: current.rails,
      ),
    );
  }

  void applyCanonicalContinueWatching(List<ContinueWatchingItem> items) {
    final current = state.value;
    if (current == null) return;
    state = AsyncData(
      HomeDiscovery(
        featured: current.featured,
        continueWatching: List.unmodifiable(
          items.take(_homeContinueWatchingLimit),
        ),
        rails: current.rails,
      ),
    );
  }

  Future<HomeDiscovery> _loadHome({required String? ownerKey}) {
    final active = _activeHomeRequest;
    if (active != null && _activeHomeRequestOwner == ownerKey) return active;

    late final Future<HomeDiscovery> request;
    request = _repository.home().whenComplete(() {
      if (identical(_activeHomeRequest, request)) {
        _activeHomeRequest = null;
        _activeHomeRequestOwner = null;
      }
    });
    _activeHomeRequest = request;
    _activeHomeRequestOwner = ownerKey;
    return request;
  }

  Future<HomeDiscovery> _loadAndPersistHome({required String? ownerKey}) async {
    final home = await _loadHome(ownerKey: ownerKey);
    unawaited(_persistHome(home, ownerKey: ownerKey));
    return home;
  }

  Future<void> _persistHome(
    HomeDiscovery home, {
    required String? ownerKey,
  }) async {
    try {
      await _cache.write(home, ownerKey: ownerKey);
    } on Object catch (error) {
      developer.log(
        'cache write failure=${error.runtimeType}',
        name: 'TOBY TV discovery',
      );
    }
  }

  bool _isCurrentOwner(String? ownerKey) =>
      ref.read(homeDiscoveryOwnerProvider) == ownerKey;

  void _logHomeFailure(Object error, {required bool cacheAvailable}) {
    developer.log(
      'failure=${classifyDiscoveryFailure(error).name}; '
      'cache available=$cacheAvailable',
      name: 'TOBY TV discovery',
    );
  }

  Future<void> toggleMyList(CatalogueTitle title) {
    final active = _activeMyListMutations[title.id];
    if (active != null) return active;

    late final Future<void> operation;
    operation = _toggleMyList(title).whenComplete(() {
      if (identical(_activeMyListMutations[title.id], operation)) {
        _activeMyListMutations.remove(title.id);
      }
    });
    _activeMyListMutations[title.id] = operation;
    return operation;
  }

  Future<void> _toggleMyList(CatalogueTitle title) async {
    final current = state.value;
    if (current == null) return;
    final isSaved = current.containsInMyList(title.id);
    if (isSaved) {
      await _repository.removeFromMyList(title.id);
      applyConfirmedMyList(title, isSaved: false);
      _synchronizeActiveMyList(ref, title: title, isSaved: false);
    } else {
      final item = await _repository.addToMyList(title.id);
      applyConfirmedMyList(item.title, isSaved: true);
      _synchronizeActiveMyList(
        ref,
        title: item.title,
        item: item,
        isSaved: true,
      );
    }
  }

  void applyConfirmedMyList(CatalogueTitle title, {required bool isSaved}) {
    final current = state.value;
    if (current == null) return;
    state = AsyncData(
      HomeDiscovery(
        featured: current.featured,
        continueWatching: current.continueWatching,
        rails: _updateHomeMyListRail(current.rails, title, isSaved: isSaved),
      ),
    );
    _synchronizeActiveMyListMembership(ref, title.id, isSaved: isSaved);
  }

  void applyCanonicalMyList(List<MyListItem> items) {
    final current = state.value;
    if (current == null) return;
    state = AsyncData(
      HomeDiscovery(
        featured: current.featured,
        continueWatching: current.continueWatching,
        rails: _replaceHomeMyListRail(
          current.rails,
          items.map((item) => item.title).toList(growable: false),
        ),
      ),
    );
  }
}

class SearchState {
  const SearchState({
    required this.query,
    required this.items,
    this.kind,
    this.nextCursor,
    this.isLoadingMore = false,
    this.isRefreshing = false,
    this.refreshError,
    this.loadMoreError,
  });

  const SearchState.initial()
    : query = '',
      items = const [],
      kind = null,
      nextCursor = null,
      isLoadingMore = false,
      isRefreshing = false,
      refreshError = null,
      loadMoreError = null;

  final String query;
  final CatalogueKind? kind;
  final List<CatalogueTitle> items;
  final String? nextCursor;
  final bool isLoadingMore;
  final bool isRefreshing;
  final Object? refreshError;
  final Object? loadMoreError;
  bool get hasRefreshError => refreshError != null;
  bool get hasLoadMoreError => loadMoreError != null;

  SearchState copyWith({
    List<CatalogueTitle>? items,
    String? nextCursor,
    bool clearCursor = false,
    bool? isLoadingMore,
    bool? isRefreshing,
    Object? refreshError,
    bool clearRefreshError = false,
    Object? loadMoreError,
    bool clearLoadMoreError = false,
  }) => SearchState(
    query: query,
    kind: kind,
    items: items ?? this.items,
    nextCursor: clearCursor ? null : nextCursor ?? this.nextCursor,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    isRefreshing: isRefreshing ?? this.isRefreshing,
    refreshError: clearRefreshError ? null : refreshError ?? this.refreshError,
    loadMoreError: clearLoadMoreError
        ? null
        : loadMoreError ?? this.loadMoreError,
  );
}

class _SearchKey {
  const _SearchKey(this.query, this.kind);

  final String query;
  final CatalogueKind? kind;

  @override
  bool operator ==(Object other) =>
      other is _SearchKey && other.query == query && other.kind == kind;

  @override
  int get hashCode => Object.hash(query, kind);
}

final catalogueSearchProvider =
    AsyncNotifierProvider<CatalogueSearchController, SearchState>(
      CatalogueSearchController.new,
    );

class CatalogueSearchController extends AsyncNotifier<SearchState> {
  late DiscoveryRepository _repository;
  final Map<_SearchKey, Future<DiscoveryPage<CatalogueTitle>>> _activeSearches =
      {};
  var _generation = 0;
  String _currentQuery = '';
  CatalogueKind? _currentKind;

  @override
  Future<SearchState> build() async {
    _repository = ref.read(discoveryRepositoryProvider);
    return const SearchState.initial();
  }

  Future<void> search(String query, {CatalogueKind? kind}) {
    final normalized = _normalizeSearchQuery(query);
    if (normalized.isEmpty) {
      _generation++;
      _currentQuery = '';
      _currentKind = null;
      state = const AsyncData(SearchState.initial());
      return Future.value();
    }
    _currentQuery = normalized;
    _currentKind = kind;
    final generation = ++_generation;
    final key = _SearchKey(normalized.toLowerCase(), kind);
    final previous = state.value;
    final hasUsableResults = previous != null && previous.items.isNotEmpty;
    state = hasUsableResults
        ? AsyncData(
            SearchState(
              query: normalized,
              kind: kind,
              items: previous.items,
              nextCursor: previous.nextCursor,
              isRefreshing: true,
            ),
          )
        : const AsyncLoading();
    return _completeSearch(
      request: _searchRequest(key, normalized, kind),
      generation: generation,
      query: normalized,
      kind: kind,
      fallback: hasUsableResults ? previous : null,
    );
  }

  Future<void> retry() async {
    if (_currentQuery.isEmpty) return;
    await search(_currentQuery, kind: _currentKind);
  }

  Future<void> loadMore() async {
    final current = state.value;
    if (current == null ||
        current.nextCursor == null ||
        current.isLoadingMore ||
        current.isRefreshing) {
      return;
    }
    final generation = _generation;
    state = AsyncData(
      current.copyWith(isLoadingMore: true, clearLoadMoreError: true),
    );
    try {
      final page = await _repository.search(
        query: current.query,
        kind: current.kind,
        cursor: current.nextCursor,
      );
      if (generation != _generation) return;
      state = AsyncData(
        current.copyWith(
          items: [...current.items, ...page.items],
          nextCursor: page.nextCursor,
          clearCursor: page.nextCursor == null,
          isLoadingMore: false,
          clearLoadMoreError: true,
        ),
      );
    } catch (error) {
      if (generation != _generation) return;
      state = AsyncData(
        current.copyWith(isLoadingMore: false, loadMoreError: error),
      );
    }
  }

  Future<DiscoveryPage<CatalogueTitle>> _searchRequest(
    _SearchKey key,
    String query,
    CatalogueKind? kind,
  ) {
    final active = _activeSearches[key];
    if (active != null) return active;

    late final Future<DiscoveryPage<CatalogueTitle>> request;
    request = _repository.search(query: query, kind: kind).whenComplete(() {
      if (identical(_activeSearches[key], request)) {
        _activeSearches.remove(key);
      }
    });
    _activeSearches[key] = request;
    return request;
  }

  Future<void> _completeSearch({
    required Future<DiscoveryPage<CatalogueTitle>> request,
    required int generation,
    required String query,
    required CatalogueKind? kind,
    required SearchState? fallback,
  }) async {
    try {
      final page = await request;
      if (generation != _generation) return;
      state = AsyncData(
        SearchState(
          query: query,
          kind: kind,
          items: page.items,
          nextCursor: page.nextCursor,
        ),
      );
    } catch (error, stackTrace) {
      if (generation != _generation) return;
      state = fallback == null
          ? AsyncError(error, stackTrace)
          : AsyncData(
              SearchState(
                query: query,
                kind: kind,
                items: fallback.items,
                refreshError: error,
              ),
            );
    }
  }
}

String _normalizeSearchQuery(String query) =>
    query.trim().replaceAll(RegExp(r'\s+'), ' ');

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

final myListMembershipProvider = AsyncNotifierProvider.autoDispose
    .family<MyListMembershipController, bool, String>(
      MyListMembershipController.new,
    );

class MyListMembershipController extends AsyncNotifier<bool> {
  MyListMembershipController(this.titleId);

  final String titleId;
  late DiscoveryRepository _repository;
  Future<void>? _activeMutation;

  @override
  Future<bool> build() async {
    _repository = ref.read(discoveryRepositoryProvider);
    return _repository.isInMyList(titleId);
  }

  Future<void> toggle(CatalogueTitle title) {
    if (title.id != titleId) {
      return Future.error(
        ArgumentError.value(title.id, 'title.id', 'Membership title mismatch'),
      );
    }
    final active = _activeMutation;
    if (active != null) return active;

    late final Future<void> operation;
    operation = _toggle(title).whenComplete(() {
      if (identical(_activeMutation, operation)) _activeMutation = null;
    });
    _activeMutation = operation;
    return operation;
  }

  Future<void> _toggle(CatalogueTitle title) async {
    final previous = state;
    final saved = previous.value;
    if (saved == null) return;
    try {
      if (saved) {
        await _repository.removeFromMyList(titleId);
        state = const AsyncData(false);
        _synchronizeConfirmedMembership(ref, title: title, isSaved: false);
      } else {
        final item = await _repository.addToMyList(titleId);
        state = const AsyncData(true);
        _synchronizeConfirmedMembership(
          ref,
          title: item.title,
          item: item,
          isSaved: true,
        );
      }
    } catch (_) {
      state = previous;
      rethrow;
    }
  }

  void applyConfirmed({required bool isSaved}) {
    state = AsyncData(isSaved);
  }
}

class MyListController extends AsyncNotifier<PagedDiscoveryState<MyListItem>> {
  late DiscoveryRepository _repository;
  Future<PagedDiscoveryState<MyListItem>>? _activeRequest;
  Future<void>? _activeReconciliation;
  int? _activeReconciliationRevision;
  var _reconcileAgain = false;
  var _localRevision = 0;
  final Map<String, Future<void>> _activeRemovals = {};

  @override
  Future<PagedDiscoveryState<MyListItem>> build() async {
    _repository = ref.read(discoveryRepositoryProvider);
    return _load();
  }

  Future<PagedDiscoveryState<MyListItem>> _load() {
    final active = _activeRequest;
    if (active != null) return active;

    late final Future<PagedDiscoveryState<MyListItem>> request;
    request = _repository
        .myList()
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

  Future<void> remove(CatalogueTitle title) {
    final active = _activeRemovals[title.id];
    if (active != null) return active;

    late final Future<void> operation;
    operation = _remove(title).whenComplete(() {
      if (identical(_activeRemovals[title.id], operation)) {
        _activeRemovals.remove(title.id);
      }
    });
    _activeRemovals[title.id] = operation;
    return operation;
  }

  Future<void> _remove(CatalogueTitle title) async {
    await _repository.removeFromMyList(title.id);
    applyConfirmedRemove(title.id);
    if (ref.exists(homeDiscoveryProvider)) {
      ref
          .read(homeDiscoveryProvider.notifier)
          .applyConfirmedMyList(title, isSaved: false);
    }
    _synchronizeActiveMyListMembership(ref, title.id, isSaved: false);
    reconcileInBackground();
  }

  void applyConfirmedAdd(MyListItem item) {
    final current = state.value;
    if (current == null) return;
    _localRevision++;
    final items =
        [
          item,
          ...current.items.where(
            (candidate) => candidate.title.id != item.title.id,
          ),
        ]..sort((left, right) {
          final added = right.addedAt.compareTo(left.addedAt);
          return added != 0 ? added : left.id.compareTo(right.id);
        });
    state = AsyncData(current.copyWith(items: List.unmodifiable(items)));
  }

  void applyConfirmedRemove(String titleId) {
    final current = state.value;
    if (current == null) return;
    _localRevision++;
    state = AsyncData(
      current.copyWith(
        items: current.items
            .where((item) => item.title.id != titleId)
            .toList(growable: false),
      ),
    );
  }

  void reconcileInBackground() {
    if (_activeReconciliation != null) {
      if (_activeReconciliationRevision != _localRevision) {
        _reconcileAgain = true;
      }
      return;
    }
    unawaited(reconcile());
  }

  Future<void> reconcile() {
    final active = _activeReconciliation;
    if (active != null) return active;

    final revision = _localRevision;
    _activeReconciliationRevision = revision;
    late final Future<void> operation;
    operation = _reconcile(revision).whenComplete(() {
      if (!identical(_activeReconciliation, operation)) return;
      _activeReconciliation = null;
      _activeReconciliationRevision = null;
      if (_reconcileAgain) {
        _reconcileAgain = false;
        reconcileInBackground();
      }
    });
    _activeReconciliation = operation;
    return operation;
  }

  Future<void> _reconcile(int revision) async {
    final previous = state.value;
    try {
      final refreshed = await _load();
      if (_localRevision != revision) return;
      state = AsyncData(refreshed);
      if (ref.exists(homeDiscoveryProvider)) {
        ref
            .read(homeDiscoveryProvider.notifier)
            .applyCanonicalMyList(refreshed.items);
      }
    } catch (error, stackTrace) {
      if (previous == null && state.value == null) {
        state = AsyncError(error, stackTrace);
      }
    }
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
          items: _mergeMyListPages(current.items, page.items),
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

const _homeMyListRailLimit = 10;

void _synchronizeActiveMyList(
  Ref ref, {
  required CatalogueTitle title,
  required bool isSaved,
  MyListItem? item,
}) {
  _synchronizeActiveMyListMembership(ref, title.id, isSaved: isSaved);
  if (!ref.exists(myListControllerProvider)) return;

  final myList = ref.read(myListControllerProvider.notifier);
  if (isSaved) {
    myList.applyConfirmedAdd(item!);
  } else {
    myList.applyConfirmedRemove(title.id);
  }
  myList.reconcileInBackground();
}

void _synchronizeActiveMyListMembership(
  Ref ref,
  String titleId, {
  required bool isSaved,
}) {
  final provider = myListMembershipProvider(titleId);
  if (!ref.exists(provider)) return;
  ref.read(provider.notifier).applyConfirmed(isSaved: isSaved);
}

void _synchronizeConfirmedMembership(
  Ref ref, {
  required CatalogueTitle title,
  required bool isSaved,
  MyListItem? item,
}) {
  if (ref.exists(homeDiscoveryProvider)) {
    ref
        .read(homeDiscoveryProvider.notifier)
        .applyConfirmedMyList(title, isSaved: isSaved);
  }
  if (!ref.exists(myListControllerProvider)) return;
  final myList = ref.read(myListControllerProvider.notifier);
  if (isSaved) {
    myList.applyConfirmedAdd(item!);
  } else {
    myList.applyConfirmedRemove(title.id);
  }
  myList.reconcileInBackground();
}

List<MyListItem> _mergeMyListPages(
  List<MyListItem> current,
  List<MyListItem> incoming,
) {
  final seenTitleIds = <String>{};
  return List.unmodifiable([
    for (final item in [...current, ...incoming])
      if (seenTitleIds.add(item.title.id)) item,
  ]);
}

List<DiscoveryRail> _updateHomeMyListRail(
  List<DiscoveryRail> rails,
  CatalogueTitle title, {
  required bool isSaved,
}) {
  final current = <CatalogueTitle>[];
  for (final rail in rails) {
    if (rail.key == 'my-list') {
      current.addAll(rail.items);
      break;
    }
  }
  final updated = current
      .where((item) => item.id != title.id)
      .toList(growable: true);
  if (isSaved) updated.insert(0, title);
  return _replaceHomeMyListRail(rails, updated);
}

List<DiscoveryRail> _replaceHomeMyListRail(
  List<DiscoveryRail> rails,
  List<CatalogueTitle> titles,
) {
  final limited = titles.take(_homeMyListRailLimit).toList(growable: false);
  final updated = rails
      .where((rail) => rail.key != 'my-list')
      .toList(growable: true);
  if (limited.isNotEmpty) {
    updated.insert(
      0,
      DiscoveryRail(key: 'my-list', title: 'My List', items: limited),
    );
  }
  return List.unmodifiable(updated);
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
  Future<void>? _activeReconciliation;
  int? _activeReconciliationRevision;
  var _reconcileAgain = false;
  var _localRevision = 0;
  final Map<String, Future<void>> _activeRemovals = {};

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

  Future<void> reconcile() {
    final active = _activeReconciliation;
    if (active != null) return active;

    final revision = _localRevision;
    _activeReconciliationRevision = revision;
    late final Future<void> operation;
    operation = _reconcile(revision).whenComplete(() {
      if (!identical(_activeReconciliation, operation)) return;
      _activeReconciliation = null;
      _activeReconciliationRevision = null;
      if (_reconcileAgain) {
        _reconcileAgain = false;
        reconcileInBackground();
      }
    });
    _activeReconciliation = operation;
    return operation;
  }

  Future<void> _reconcile(int revision) async {
    final previous = state.value;
    try {
      final refreshed = await _load();
      if (_localRevision != revision) return;
      state = AsyncData(refreshed);
      if (ref.exists(homeDiscoveryProvider)) {
        ref
            .read(homeDiscoveryProvider.notifier)
            .applyCanonicalContinueWatching(refreshed.items);
      }
    } catch (error, stackTrace) {
      if (_localRevision != revision) return;
      state = previous == null
          ? AsyncError(error, stackTrace)
          : AsyncData(previous);
    }
  }

  void applyConfirmedProgress(ContinueWatchingItem progress) {
    final current = state.value;
    if (current == null) return;
    _localRevision++;
    state = AsyncData(
      current.copyWith(items: _mergeConfirmedProgress(current.items, progress)),
    );
  }

  Future<void> remove(String progressId) {
    final active = _activeRemovals[progressId];
    if (active != null) return active;

    late final Future<void> operation;
    operation = _remove(progressId).whenComplete(() {
      if (identical(_activeRemovals[progressId], operation)) {
        _activeRemovals.remove(progressId);
      }
    });
    _activeRemovals[progressId] = operation;
    return operation;
  }

  Future<void> _remove(String progressId) async {
    await _repository.removeProgress(progressId);
    _localRevision++;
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
    if (ref.exists(homeDiscoveryProvider)) {
      ref
          .read(homeDiscoveryProvider.notifier)
          .applyConfirmedProgressRemoval(progressId);
    }
    reconcileInBackground();
  }

  void reconcileInBackground() {
    if (_activeReconciliation != null) {
      if (_activeReconciliationRevision != _localRevision) {
        _reconcileAgain = true;
      }
      return;
    }
    unawaited(reconcile());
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
