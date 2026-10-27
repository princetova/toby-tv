import '../domain/catalogue_models.dart';

enum CatalogueHomeCategory {
  home('Home'),
  myList('My List', deferred: true),
  availableForDownload('Available for download', deferred: true),
  action('Action'),
  anime('Anime'),
  astrology('Astrology'),
  bookAdaptations('Book Adaptations'),
  comedies('Comedies'),
  crime('Crime'),
  horror('Horror'),
  kidsAndFamily('Kids & Family'),
  moods('Moods'),
  musicAndMusicals('Music and Musicals'),
  reality('Reality'),
  romance('Romance'),
  scienceFiction('Sci-Fi'),
  sports('Sports'),
  thrillers('Thrillers');

  const CatalogueHomeCategory(this.label, {this.deferred = false});

  final String label;
  final bool deferred;
}

abstract final class CatalogueHomeSelector {
  static List<CatalogueTitle> forCategory(
    List<CatalogueTitle> titles,
    CatalogueHomeCategory category,
  ) {
    if (category == CatalogueHomeCategory.home) return titles;
    if (category.deferred || titles.isEmpty) return const [];

    final genreSlugs = _genreSlugs[category] ?? const <String>{};
    final matching = titles
        .where(
          (title) => title.genres.any(
            (genre) => genreSlugs.contains(genre.slug.toLowerCase()),
          ),
        )
        .toList(growable: false);
    // Category pages must remain truthful. If no catalogue title carries the
    // requested genre, render the category as empty rather than substituting
    // unrelated titles from elsewhere in the catalogue.
    return matching;
  }

  static const _genreSlugs = <CatalogueHomeCategory, Set<String>>{
    CatalogueHomeCategory.action: {'action'},
    CatalogueHomeCategory.anime: {'anime'},
    CatalogueHomeCategory.bookAdaptations: {'book-adaptations'},
    CatalogueHomeCategory.comedies: {'comedies', 'comedy'},
    CatalogueHomeCategory.crime: {'crime'},
    CatalogueHomeCategory.horror: {'horror'},
    CatalogueHomeCategory.kidsAndFamily: {'kids-family', 'family'},
    CatalogueHomeCategory.musicAndMusicals: {'music', 'musicals'},
    CatalogueHomeCategory.reality: {'reality'},
    CatalogueHomeCategory.romance: {'romance'},
    CatalogueHomeCategory.scienceFiction: {'science-fiction', 'sci-fi'},
    CatalogueHomeCategory.sports: {'sports'},
    CatalogueHomeCategory.thrillers: {'thrillers', 'thriller'},
  };
}
