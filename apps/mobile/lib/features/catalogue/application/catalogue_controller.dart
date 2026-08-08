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
          items: [...current.items, ...page.items],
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

final movieDetailsProvider = FutureProvider.autoDispose
    .family<CatalogueTitle, String>(
      (ref, slug) => ref.watch(catalogueRepositoryProvider).movie(slug),
    );

final seriesDetailsProvider = FutureProvider.autoDispose
    .family<CatalogueTitle, String>(
      (ref, slug) => ref.watch(catalogueRepositoryProvider).series(slug),
    );

final seriesSeasonsProvider = FutureProvider.autoDispose
    .family<List<CatalogueSeason>, String>(
      (ref, slug) => ref.watch(catalogueRepositoryProvider).seasons(slug),
    );

typedef SeasonRequest = ({String slug, int seasonNumber});
typedef EpisodeRequest = ({String slug, int seasonNumber, int episodeNumber});

final seasonEpisodesProvider = FutureProvider.autoDispose
    .family<List<CatalogueEpisode>, SeasonRequest>(
      (ref, request) => ref
          .watch(catalogueRepositoryProvider)
          .episodes(request.slug, request.seasonNumber),
    );

final episodeDetailsProvider = FutureProvider.autoDispose
    .family<CatalogueEpisode, EpisodeRequest>(
      (ref, request) => ref
          .watch(catalogueRepositoryProvider)
          .episode(request.slug, request.seasonNumber, request.episodeNumber),
    );
