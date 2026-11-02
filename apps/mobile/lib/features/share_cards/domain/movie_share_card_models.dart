import '../../catalogue/domain/catalogue_models.dart';

enum MovieShareVariant {
  nowWatching('Now watching'),
  recommend('Watch this on TOBY TV');

  const MovieShareVariant(this.headline);

  final String headline;
}

class TobyMovieDeepLink {
  const TobyMovieDeepLink._();

  static Uri forMovie(CatalogueTitle title) =>
      Uri(scheme: 'tobytv', host: 'movie', pathSegments: [title.slug]);

  static String? movieSlug(Uri uri) {
    if (uri.scheme != 'tobytv' || uri.host != 'movie') return null;
    if (uri.pathSegments.length != 1) return null;
    final slug = uri.pathSegments.single.trim();
    return slug.isEmpty ? null : slug;
  }
}

/// The precise playable item being shared. This stays client-side because the
/// existing share-card flow has no backend state or external-link resolver.
class EpisodeShareTarget {
  const EpisodeShareTarget({required this.series, required this.episode});

  final CatalogueTitle series;
  final CatalogueEpisode episode;

  String get episodeLabel =>
      'S${episode.seasonNumber} E${episode.episodeNumber} · ${episode.title}';
}

class TobyEpisodeDeepLink {
  const TobyEpisodeDeepLink._();

  static Uri forEpisode(EpisodeShareTarget target) => Uri(
    scheme: 'tobytv',
    host: 'episode',
    pathSegments: [
      target.series.slug,
      '${target.episode.seasonNumber}',
      '${target.episode.episodeNumber}',
    ],
  );

  static ({String seriesSlug, int seasonNumber, int episodeNumber})?
  episodeRoute(Uri uri) {
    if (uri.scheme != 'tobytv' || uri.host != 'episode') return null;
    if (uri.pathSegments.length != 3) return null;
    final seriesSlug = uri.pathSegments[0].trim();
    final seasonNumber = int.tryParse(uri.pathSegments[1]);
    final episodeNumber = int.tryParse(uri.pathSegments[2]);
    if (seriesSlug.isEmpty || seasonNumber == null || episodeNumber == null) {
      return null;
    }
    return (
      seriesSlug: seriesSlug,
      seasonNumber: seasonNumber,
      episodeNumber: episodeNumber,
    );
  }
}

String movieShareText(CatalogueTitle title, MovieShareVariant variant) {
  return variant == MovieShareVariant.nowWatching
      ? "I'm watching ${title.title} on TOBYTV 🎬"
      : 'You should watch ${title.title} on TOBYTV.';
}

String episodeShareText(EpisodeShareTarget target) =>
    'Now watching ${target.series.title} — S${target.episode.seasonNumber} '
    'E${target.episode.episodeNumber}: ${target.episode.title} on TOBY TV.';
