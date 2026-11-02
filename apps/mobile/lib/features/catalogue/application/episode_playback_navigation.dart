import '../data/catalogue_repository.dart';
import '../domain/catalogue_models.dart';

/// A viewer-visible episode and its place in a series.
///
/// The catalogue endpoints already omit unavailable seasons and episodes. This
/// resolver still requires [CatalogueEpisode.playbackAvailable] so a next
/// action can never point at an episode whose media is not ready.
class EpisodePlaybackTarget {
  const EpisodePlaybackTarget({
    required this.seriesId,
    required this.seriesSlug,
    required this.episode,
  });

  final String seriesId;
  final String seriesSlug;
  final CatalogueEpisode episode;

  String get label =>
      'S${episode.seasonNumber} E${episode.episodeNumber} · ${episode.title}';
}

class EpisodePlaybackNeighbors {
  const EpisodePlaybackNeighbors({this.previous, this.next});

  final EpisodePlaybackTarget? previous;
  final EpisodePlaybackTarget? next;
}

/// Resolves previous/current/next from the same viewer catalogue used by the
/// Series screen. Sorting here is deliberate: UI list order is presentation
/// detail, while this establishes the playback order contract.
class EpisodePlaybackNavigator {
  const EpisodePlaybackNavigator(this._catalogue);

  final CatalogueRepository _catalogue;

  Future<EpisodePlaybackNeighbors> neighborsFor(
    EpisodePlaybackTarget current,
  ) async {
    final seasons = (await _catalogue.seasons(current.seriesSlug)).toList()
      ..sort((left, right) => left.seasonNumber.compareTo(right.seasonNumber));

    final ordered = <CatalogueEpisode>[];
    for (final season in seasons) {
      final episodes =
          (await _catalogue.episodes(current.seriesSlug, season.seasonNumber))
              .where(
                (episode) => episode.isAvailable && episode.playbackAvailable,
              )
              .toList()
            ..sort(
              (left, right) =>
                  left.episodeNumber.compareTo(right.episodeNumber),
            );
      ordered.addAll(episodes);
    }

    final index = ordered.indexWhere(
      (episode) => episode.id == current.episode.id,
    );
    if (index < 0) return const EpisodePlaybackNeighbors();

    EpisodePlaybackTarget targetFor(CatalogueEpisode episode) =>
        EpisodePlaybackTarget(
          seriesId: current.seriesId,
          seriesSlug: current.seriesSlug,
          episode: episode,
        );

    return EpisodePlaybackNeighbors(
      previous: index > 0 ? targetFor(ordered[index - 1]) : null,
      next: index + 1 < ordered.length ? targetFor(ordered[index + 1]) : null,
    );
  }
}
