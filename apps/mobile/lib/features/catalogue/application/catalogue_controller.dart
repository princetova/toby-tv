import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../data/catalogue_repository.dart';
import '../domain/catalogue_models.dart';

final catalogueRepositoryProvider = Provider<CatalogueRepository>(
  (ref) => HttpCatalogueRepository(
    ref.watch(authApiClientProvider),
    ref.watch(firebaseAuthGatewayProvider),
  ),
);

class CatalogueFilter {
  const CatalogueFilter({this.kind, this.genre});
  final CatalogueKind? kind;
  final String? genre;
}

class CatalogueState {
  const CatalogueState({
    required this.items,
    required this.genres,
    required this.filter,
    this.nextCursor,
    this.isLoadingMore = false,
  });

  final List<CatalogueTitle> items;
  final List<CatalogueGenre> genres;
  final CatalogueFilter filter;
  final String? nextCursor;
  final bool isLoadingMore;

  CatalogueState copyWith({
    List<CatalogueTitle>? items,
    List<CatalogueGenre>? genres,
    CatalogueFilter? filter,
    String? nextCursor,
    bool clearCursor = false,
    bool? isLoadingMore,
  }) => CatalogueState(
    items: items ?? this.items,
    genres: genres ?? this.genres,
    filter: filter ?? this.filter,
    nextCursor: clearCursor ? null : nextCursor ?? this.nextCursor,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
  );
}

final catalogueControllerProvider =
    AsyncNotifierProvider<CatalogueController, CatalogueState>(
      CatalogueController.new,
    );

class CatalogueController extends AsyncNotifier<CatalogueState> {
  late CatalogueRepository _repository;
  var _filter = const CatalogueFilter();

  @override
  Future<CatalogueState> build() async {
    _repository = ref.read(catalogueRepositoryProvider);
    return _load(_filter);
  }

  Future<void> selectKind(CatalogueKind? kind) async {
    _filter = CatalogueFilter(kind: kind);
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => _load(_filter));
  }

  Future<void> selectGenre(String? genre) async {
    _filter = CatalogueFilter(kind: _filter.kind, genre: genre);
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => _load(_filter));
  }

  Future<void> retry() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => _load(_filter));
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
      final page = await _repository.browse(
        kind: current.filter.kind,
        genre: current.filter.genre,
        cursor: current.nextCursor,
      );
      state = AsyncData(
        current.copyWith(
          items: _mergeUniqueTitles(current.items, page.items),
          genres: page.genres,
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

  Future<CatalogueState> _load(CatalogueFilter filter) async {
    final page = await _repository.browse(
      kind: filter.kind,
      genre: filter.genre,
    );
    return CatalogueState(
      items: page.items,
      genres: page.genres,
      filter: filter,
      nextCursor: page.nextCursor,
    );
  }
}

List<CatalogueTitle> _mergeUniqueTitles(
  List<CatalogueTitle> current,
  List<CatalogueTitle> incoming,
) {
  final ids = current.map((title) => title.id).toSet();
  return List.unmodifiable([
    ...current,
    ...incoming.where((title) => ids.add(title.id)),
  ]);
}

final catalogueDetailRetentionDurationProvider = Provider<Duration>(
  (_) => const Duration(minutes: 2),
);

final movieDetailsProvider = FutureProvider.autoDispose
    .family<CatalogueTitle, String>((ref, slug) {
      final repository = ref.watch(catalogueRepositoryProvider);
      return _loadRetained(ref, () => repository.movie(slug));
    });

final seriesDetailsProvider = FutureProvider.autoDispose
    .family<CatalogueTitle, String>((ref, slug) {
      final repository = ref.watch(catalogueRepositoryProvider);
      return _loadRetained(ref, () => repository.series(slug));
    });

final seriesSeasonsProvider = FutureProvider.autoDispose
    .family<List<CatalogueSeason>, String>((ref, slug) {
      final repository = ref.watch(catalogueRepositoryProvider);
      return _loadRetained(ref, () => repository.seasons(slug));
    });

typedef SeasonRequest = ({String slug, int seasonNumber});
typedef EpisodeRequest = ({String slug, int seasonNumber, int episodeNumber});

final seasonEpisodesProvider = FutureProvider.autoDispose
    .family<List<CatalogueEpisode>, SeasonRequest>((ref, request) {
      final repository = ref.watch(catalogueRepositoryProvider);
      return _loadRetained(
        ref,
        () => repository.episodes(request.slug, request.seasonNumber),
      );
    });

final episodeDetailsProvider = FutureProvider.autoDispose
    .family<CatalogueEpisode, EpisodeRequest>((ref, request) {
      final repository = ref.watch(catalogueRepositoryProvider);
      return _loadRetained(
        ref,
        () => repository.episode(
          request.slug,
          request.seasonNumber,
          request.episodeNumber,
        ),
      );
    });

final seriesSelectedSeasonProvider = NotifierProvider.autoDispose
    .family<SeriesSelectedSeasonController, int?, String>(
      SeriesSelectedSeasonController.new,
    );

class SeriesSelectedSeasonController extends Notifier<int?> {
  SeriesSelectedSeasonController(this.slug);

  final String slug;

  @override
  int? build() {
    _retain(ref);
    return null;
  }

  void select(int seasonNumber) => state = seasonNumber;
}

Future<T> _loadRetained<T>(Ref ref, Future<T> Function() load) async {
  final link = _retain(ref);
  try {
    return await load();
  } catch (_) {
    link();
    rethrow;
  }
}

void Function() _retain(Ref ref) {
  final link = ref.keepAlive();
  final duration = ref.read(catalogueDetailRetentionDurationProvider);
  Timer? expiry;

  ref.onCancel(() {
    expiry?.cancel();
    if (duration == Duration.zero) {
      link.close();
      return;
    }
    expiry = Timer(duration, link.close);
  });
  ref.onResume(() {
    expiry?.cancel();
    expiry = null;
  });
  ref.onDispose(() => expiry?.cancel());
  return link.close;
}
