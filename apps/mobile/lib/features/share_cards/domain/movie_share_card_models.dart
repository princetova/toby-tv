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

String movieShareText(CatalogueTitle title, MovieShareVariant variant) {
  return variant == MovieShareVariant.nowWatching
      ? "I'm watching ${title.title} on TOBYTV 🎬"
      : 'You should watch ${title.title} on TOBYTV.';
}
