import 'dart:async';

import 'package:toby_tv/features/catalogue/data/catalogue_repository.dart';
import 'package:toby_tv/features/catalogue/domain/catalogue_models.dart';

const drama = CatalogueGenre(name: 'Drama', slug: 'drama');
const scienceFiction = CatalogueGenre(
  name: 'Science Fiction',
  slug: 'science-fiction',
);

const lumenDrift = CatalogueTitle(
  id: 'movie-1',
  kind: CatalogueKind.movie,
  title: 'Lumen Drift',
  slug: 'lumen-drift',
  synopsis: 'A survey pilot follows a ribbon of light beyond the mapped edge.',
  releaseYear: 2026,
  maturityRating: 'PG',
  runtimeMinutes: 104,
  genres: [drama, scienceFiction],
);

const quietCircuit = CatalogueTitle(
  id: 'movie-2',
  kind: CatalogueKind.movie,
  title: 'The Quiet Circuit',
  slug: 'the-quiet-circuit',
  synopsis: 'Two engineers decode a pattern inside a silent city.',
  releaseYear: 2025,
  maturityRating: '12',
  runtimeMinutes: 96,
  genres: [drama],
);

const atlasStation = CatalogueTitle(
  id: 'series-1',
  kind: CatalogueKind.series,
  title: 'Atlas Station',
  slug: 'atlas-station',
  synopsis:
      'An orbital archive safeguards memories of worlds that never existed.',
  releaseYear: 2026,
  maturityRating: 'PG',
  genres: [drama, scienceFiction],
);

const bigBuckBunny = CatalogueTitle(
  id: 'movie-3',
  kind: CatalogueKind.movie,
  title: 'Big Buck Bunny',
  slug: 'big-buck-bunny',
  synopsis: 'An open animated short created by the Blender Foundation.',
  releaseYear: 2008,
  maturityRating: 'G',
  runtimeMinutes: 10,
  posterRef: 'https://image.mux.com/signed-id/thumbnail.jpg?token=poster-token',
  backdropRef:
      'https://image.mux.com/signed-id/thumbnail.jpg?token=backdrop-token',
  playbackAvailable: true,
  licenceName: 'Creative Commons Attribution 3.0',
  attributionText:
      'Big Buck Bunny\n© 2008 Blender Foundation | www.bigbuckbunny.org\nLicensed under CC BY 3.0',
  rightsSourceUrl: 'https://www.bigbuckbunny.org/',
  genres: [drama],
);

const atlasSeasons = [
  CatalogueSeason(
    id: 'season-1',
    seasonNumber: 1,
    title: 'First Orbit',
    synopsis: 'A message arrives.',
    episodeCount: 2,
  ),
  CatalogueSeason(
    id: 'season-2',
    seasonNumber: 2,
    title: 'Second Orbit',
    synopsis: 'A new route opens.',
    episodeCount: 1,
  ),
];

const atlasEpisodes = [
  CatalogueEpisode(
    id: 'episode-1',
    seasonNumber: 1,
    episodeNumber: 1,
    title: 'The Unsent Map',
    synopsis: 'The crew discovers an impossible map.',
    runtimeMinutes: 45,
    isAvailable: true,
    playbackAvailable: true,
  ),
  CatalogueEpisode(
    id: 'episode-2',
    seasonNumber: 1,
    episodeNumber: 2,
    title: 'A Borrowed Horizon',
    synopsis: 'A horizon appears inside the archive.',
    runtimeMinutes: 46,
    isAvailable: true,
    playbackAvailable: true,
  ),
  CatalogueEpisode(
    id: 'episode-3',
    seasonNumber: 2,
    episodeNumber: 1,
    title: 'Signal Garden',
    synopsis: 'A field of signals changes the station.',
    runtimeMinutes: 47,
    isAvailable: true,
    playbackAvailable: true,
  ),
];

class FakeCatalogueRepository implements CatalogueRepository {
  FakeCatalogueRepository({
    this.items = const [lumenDrift, quietCircuit, atlasStation],
    this.failBrowseOnce = false,
    this.failLoadMoreOnce = false,
    this.duplicateSecondPage = false,
    this.failMovie = false,
    this.failSeries = false,
    this.failSeasons = false,
    this.failEpisodes = false,
    this.failEpisode = false,
    this.movieGate,
    this.seriesGate,
    this.seasonsGate,
    this.episodesGate,
    this.episodeGate,
    this.episodeItems = atlasEpisodes,
  });

  final List<CatalogueTitle> items;
  bool failBrowseOnce;
  bool failLoadMoreOnce;
  final bool duplicateSecondPage;
  bool failMovie;
  bool failSeries;
  bool failSeasons;
  bool failEpisodes;
  bool failEpisode;
  Completer<void>? movieGate;
  Completer<void>? seriesGate;
  Completer<void>? seasonsGate;
  Completer<void>? episodesGate;
  Completer<void>? episodeGate;
  final List<CatalogueEpisode> episodeItems;
  int browseCalls = 0;
  int movieCalls = 0;
  int seriesCalls = 0;
  int seasonsCalls = 0;
  final Map<int, int> episodeListCalls = {};
  final Map<(int, int), int> episodeDetailsCalls = {};

  @override
  Future<CataloguePage> browse({
    CatalogueKind? kind,
    String? genre,
    String? cursor,
    int limit = 20,
  }) async {
    browseCalls++;
    if (failBrowseOnce) {
      failBrowseOnce = false;
      throw StateError('offline');
    }
    if (cursor != null && failLoadMoreOnce) {
      failLoadMoreOnce = false;
      throw StateError('offline');
    }
    final filtered = items
        .where((item) => kind == null || item.kind == kind)
        .where(
          (item) =>
              genre == null || item.genres.any((value) => value.slug == genre),
        )
        .toList();
    final start = cursor == null ? 0 : 2;
    final pageItems = filtered.skip(start).take(2).toList();
    if (cursor != null && duplicateSecondPage && filtered.isNotEmpty) {
      pageItems.insert(0, filtered.first);
    }
    return CataloguePage(
      items: pageItems,
      genres: const [drama, scienceFiction],
      nextCursor: start + pageItems.length < filtered.length ? 'next' : null,
    );
  }

  @override
  Future<CatalogueTitle> movie(String slug) async {
    movieCalls++;
    await movieGate?.future;
    if (failMovie) throw StateError('offline');
    return items.firstWhere(
      (item) => item.slug == slug && item.kind == CatalogueKind.movie,
    );
  }

  @override
  Future<CatalogueTitle> series(String slug) async {
    seriesCalls++;
    await seriesGate?.future;
    if (failSeries) throw StateError('offline');
    return items.firstWhere(
      (item) => item.slug == slug && item.kind == CatalogueKind.series,
    );
  }

  @override
  Future<List<CatalogueSeason>> seasons(String seriesSlug) async {
    seasonsCalls++;
    await seasonsGate?.future;
    if (failSeasons) throw StateError('offline');
    return atlasSeasons;
  }

  @override
  Future<List<CatalogueEpisode>> episodes(
    String seriesSlug,
    int seasonNumber,
  ) async {
    episodeListCalls.update(
      seasonNumber,
      (value) => value + 1,
      ifAbsent: () => 1,
    );
    await episodesGate?.future;
    if (failEpisodes) throw StateError('offline');
    return episodeItems
        .where((episode) => episode.seasonNumber == seasonNumber)
        .toList();
  }

  @override
  Future<CatalogueEpisode> episode(
    String seriesSlug,
    int seasonNumber,
    int episodeNumber,
  ) async {
    episodeDetailsCalls.update(
      (seasonNumber, episodeNumber),
      (value) => value + 1,
      ifAbsent: () => 1,
    );
    await episodeGate?.future;
    if (failEpisode) throw StateError('offline');
    return episodeItems.firstWhere(
      (episode) =>
          episode.seasonNumber == seasonNumber &&
          episode.episodeNumber == episodeNumber,
    );
  }
}
