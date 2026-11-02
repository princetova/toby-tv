import 'dart:async';

import 'package:toby_tv/features/catalogue/domain/catalogue_models.dart';
import 'package:toby_tv/features/discovery/data/discovery_repository.dart';
import 'package:toby_tv/features/discovery/domain/discovery_models.dart';

const testDiscoveryMovie = CatalogueTitle(
  id: '10000000-0000-4000-8000-000000000001',
  kind: CatalogueKind.movie,
  title: 'Big Buck Bunny',
  slug: 'big-buck-bunny',
  synopsis: 'An open animated short.',
  releaseYear: 2008,
  maturityRating: 'G',
  runtimeMinutes: 10,
  posterRef: 'https://image.example.test/bunny-poster.jpg',
  backdropRef: 'https://image.example.test/bunny.jpg',
  playbackAvailable: true,
  genres: [CatalogueGenre(name: 'Animation', slug: 'animation')],
);

const testDiscoverySeries = CatalogueTitle(
  id: '20000000-0000-4000-8000-000000000001',
  kind: CatalogueKind.series,
  title: 'Atlas Station',
  slug: 'atlas-station',
  synopsis: 'An orbital archive safeguards impossible memories.',
  releaseYear: 2026,
  maturityRating: 'PG',
  genres: [CatalogueGenre(name: 'Drama', slug: 'drama')],
);

class FakeDiscoveryRepository implements DiscoveryRepository {
  FakeDiscoveryRepository({
    this.failHome = false,
    this.homeGate,
    this.profileEntryGate,
    List<CatalogueTitle> titles = const [
      testDiscoveryMovie,
      testDiscoverySeries,
    ],
  }) : titles = [...titles];

  final List<CatalogueTitle> titles;
  bool failHome;
  Object? homeError;
  Completer<void>? homeGate;
  Completer<void>? profileEntryGate;
  bool failMyList = false;
  Completer<void>? myListGate;
  bool failMyListMutation = false;
  Completer<void>? myListMutationGate;
  bool failContinueWatching = false;
  Completer<void>? continueWatchingGate;
  bool failRemoveProgress = false;
  Completer<void>? removeProgressGate;
  final Set<String> savedIds = {};
  final List<ContinueWatchingItem> progressItems = [];
  int homeCalls = 0;
  int profileEntryCalls = 0;
  int myListRequestCalls = 0;
  int addMyListCalls = 0;
  int removeMyListCalls = 0;
  int continueWatchingCalls = 0;
  int removeProgressCalls = 0;
  int searchCalls = 0;
  final Map<String, int> searchCallsByKey = {};
  final Map<String, Completer<void>> searchGates = {};
  final Set<String> failingSearchKeys = {};
  final Map<String, Object> searchErrorsByKey = {};
  final Map<String, List<CatalogueTitle>> searchResultsByKey = {};
  final Map<String, String> searchNextCursorByKey = {};
  int saveCalls = 0;
  Duration? lastSavedPosition;

  @override
  Future<HomeDiscovery> home() async {
    homeCalls++;
    await homeGate?.future;
    if (failHome) throw homeError ?? StateError('offline');
    return HomeDiscovery(
      featured: titles.isEmpty ? null : titles.first,
      continueWatching: progressItems
          .where(_qualifiesForContinueWatching)
          .toList(growable: false),
      rails: [
        if (savedIds.isNotEmpty)
          DiscoveryRail(
            key: 'my-list',
            title: 'My List',
            items: titles.where((item) => savedIds.contains(item.id)).toList(),
          ),
        if (titles.isNotEmpty)
          DiscoveryRail(
            key: 'recently-added',
            title: 'Recently Added',
            items: [...titles],
          ),
      ],
    );
  }

  @override
  Future<List<CatalogueTitle>> profileEntryMovies() async {
    profileEntryCalls++;
    await profileEntryGate?.future;
    return titles
        .where((title) => title.kind == CatalogueKind.movie)
        .take(3)
        .toList(growable: false);
  }

  @override
  Future<DiscoveryPage<CatalogueTitle>> search({
    required String query,
    CatalogueKind? kind,
    String? genre,
    String? cursor,
    int limit = 20,
  }) async {
    searchCalls++;
    final key = searchKey(query, kind: kind, cursor: cursor);
    searchCallsByKey.update(key, (count) => count + 1, ifAbsent: () => 1);
    await searchGates[key]?.future;
    final error = searchErrorsByKey[key];
    if (error != null) throw error;
    if (failingSearchKeys.contains(key)) throw StateError('offline');
    final matching =
        searchResultsByKey[key] ??
        titles
            .where(
              (item) => item.title.toLowerCase().contains(query.toLowerCase()),
            )
            .where((item) => kind == null || item.kind == kind)
            .where(
              (item) =>
                  genre == null ||
                  item.genres.any((candidate) => candidate.slug == genre),
            )
            .toList();
    return DiscoveryPage(
      items: matching.take(limit).toList(),
      nextCursor: searchNextCursorByKey[key],
    );
  }

  String searchKey(String query, {CatalogueKind? kind, String? cursor}) =>
      '${query.trim().toLowerCase()}|${kind?.name ?? 'all'}|${cursor ?? 'first'}';

  @override
  Future<DiscoveryPage<MyListItem>> myList({
    String? cursor,
    int limit = 20,
  }) async {
    myListRequestCalls++;
    await myListGate?.future;
    if (failMyList) throw StateError('offline');
    return DiscoveryPage(
      items: titles
          .where((item) => savedIds.contains(item.id))
          .map(
            (title) => MyListItem(
              id: 'saved-${title.id}',
              addedAt: DateTime.utc(2026, 8, 9),
              title: title,
            ),
          )
          .toList(),
    );
  }

  @override
  Future<MyListItem> addToMyList(String titleId) async {
    addMyListCalls++;
    await myListMutationGate?.future;
    if (failMyListMutation) throw StateError('mutation failed');
    savedIds.add(titleId);
    final title = titles.firstWhere((item) => item.id == titleId);
    return MyListItem(
      id: 'saved-$titleId',
      addedAt: DateTime.utc(2026, 8, 9, 12, addMyListCalls),
      title: title,
    );
  }

  @override
  Future<void> removeFromMyList(String titleId) async {
    removeMyListCalls++;
    await myListMutationGate?.future;
    if (failMyListMutation) throw StateError('mutation failed');
    savedIds.remove(titleId);
  }

  @override
  Future<bool> isInMyList(String titleId) async => savedIds.contains(titleId);

  @override
  Future<DiscoveryPage<ContinueWatchingItem>> continueWatching({
    String? cursor,
    int limit = 20,
  }) async {
    continueWatchingCalls++;
    await continueWatchingGate?.future;
    if (failContinueWatching) throw StateError('offline');
    return DiscoveryPage(
      items: progressItems
          .where(_qualifiesForContinueWatching)
          .toList(growable: false),
    );
  }

  @override
  Future<ContinueWatchingItem?> progress(
    String titleId, {
    String? episodeId,
  }) async {
    for (final item in progressItems) {
      if (item.title.id == titleId) return item;
    }
    return null;
  }

  @override
  Future<ContinueWatchingItem> saveProgress(
    String titleId, {
    String? episodeId,
    required Duration position,
    required Duration duration,
  }) async {
    saveCalls++;
    lastSavedPosition = position;
    final title = titles.firstWhere((item) => item.id == titleId);
    final item = ContinueWatchingItem(
      id: 'progress-$titleId',
      title: title,
      positionSeconds: position.inSeconds,
      durationSeconds: duration.inSeconds,
      completed:
          duration > Duration.zero &&
          position.inSeconds / duration.inSeconds >= 0.9,
      lastWatchedAt: DateTime.utc(2026, 8, 9, 12, saveCalls),
    );
    progressItems
      ..removeWhere((candidate) => candidate.id == item.id)
      ..add(item);
    return item;
  }

  @override
  Future<void> removeProgress(String progressId) async {
    removeProgressCalls++;
    await removeProgressGate?.future;
    if (failRemoveProgress) throw StateError('remove progress failed');
    progressItems.removeWhere((item) => item.id == progressId);
  }

  bool _qualifiesForContinueWatching(ContinueWatchingItem progress) =>
      !progress.completed &&
      progress.position > continueWatchingMinimumPosition;
}
