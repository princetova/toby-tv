import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/features/catalogue/application/episode_playback_navigation.dart';
import 'package:toby_tv/features/catalogue/data/catalogue_repository.dart';
import 'package:toby_tv/features/catalogue/domain/catalogue_models.dart';

void main() {
  const seriesSlug = 'the-crown';
  const seriesId = 'series-1';
  const s1e1 = CatalogueEpisode(
    id: 's1e1',
    seasonNumber: 1,
    episodeNumber: 1,
    title: 'Wolferton Splash',
    synopsis: '',
    runtimeMinutes: 57,
    isAvailable: true,
    playbackAvailable: true,
  );
  const s1e2 = CatalogueEpisode(
    id: 's1e2',
    seasonNumber: 1,
    episodeNumber: 2,
    title: 'Hyde Park Corner',
    synopsis: '',
    runtimeMinutes: 52,
    isAvailable: true,
    playbackAvailable: true,
  );
  const s2e1 = CatalogueEpisode(
    id: 's2e1',
    seasonNumber: 2,
    episodeNumber: 1,
    title: 'Misadventure',
    synopsis: '',
    runtimeMinutes: 49,
    isAvailable: true,
    playbackAvailable: true,
  );
  const hidden = CatalogueEpisode(
    id: 'hidden',
    seasonNumber: 1,
    episodeNumber: 3,
    title: 'Draft episode',
    synopsis: '',
    runtimeMinutes: 10,
    isAvailable: false,
    playbackAvailable: true,
  );

  EpisodePlaybackTarget target(CatalogueEpisode episode) =>
      EpisodePlaybackTarget(
        seriesId: seriesId,
        seriesSlug: seriesSlug,
        episode: episode,
      );

  test('orders next and previous by season then episode number', () async {
    final navigator = EpisodePlaybackNavigator(
      _NavigationCatalogue([s1e1, s1e2, hidden, s2e1]),
    );

    final first = await navigator.neighborsFor(target(s1e1));
    expect(first.previous, isNull);
    expect(first.next?.episode.id, s1e2.id);

    final middle = await navigator.neighborsFor(target(s1e2));
    expect(middle.previous?.episode.id, s1e1.id);
    expect(middle.next?.episode.id, s2e1.id);

    final last = await navigator.neighborsFor(target(s2e1));
    expect(last.previous?.episode.id, s1e2.id);
    expect(last.next, isNull);
  });
}

class _NavigationCatalogue implements CatalogueRepository {
  _NavigationCatalogue(this._episodes);

  final List<CatalogueEpisode> _episodes;

  @override
  Future<CataloguePage> browse({
    CatalogueKind? kind,
    String? genre,
    String? cursor,
    int limit = 20,
  }) => throw UnimplementedError();

  @override
  Future<CatalogueEpisode> episode(
    String seriesSlug,
    int seasonNumber,
    int episodeNumber,
  ) => throw UnimplementedError();

  @override
  Future<List<CatalogueEpisode>> episodes(
    String seriesSlug,
    int seasonNumber,
  ) async => _episodes
      .where((episode) => episode.seasonNumber == seasonNumber)
      .toList(growable: false);

  @override
  Future<CatalogueTitle> movie(String slug) => throw UnimplementedError();

  @override
  Future<CatalogueTitle> series(String slug) => throw UnimplementedError();

  @override
  Future<List<CatalogueSeason>> seasons(String seriesSlug) async => const [
    CatalogueSeason(id: 's2', seasonNumber: 2, title: '2', episodeCount: 1),
    CatalogueSeason(id: 's1', seasonNumber: 1, title: '1', episodeCount: 3),
  ];
}
