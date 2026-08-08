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
  static const railTitles = [
    'Because you liked…',
    'Continue watching',
    'Your Next Watch',
    'My List',
    'Only on Toby TV',
    'Perfect popcorn movies',
    'TV Shows set in New York City',
    'Emmy-winning TV Comedies',
    'US Reality TV',
    'Comedy Movies about Friendship',
    'Because you added…to your list',
    'Because you watched…',
    'Today’s Top Picks for You',
  ];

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
    if (matching.isNotEmpty) return matching;

    // Some menu labels are presentation groupings rather than API genres.
    // Until recommendation metadata exists, keep those views useful through a
    // deterministic, explicitly local catalogue subset.
    final offset = category.index % titles.length;
    final count = titles.length == 1 ? 1 : titles.length - 1;
    return List.generate(
      count,
      (index) => titles[(offset + index) % titles.length],
      growable: false,
    );
  }

  static List<CatalogueTitle> forRail(
    List<CatalogueTitle> titles,
    int railIndex,
  ) {
    if (titles.isEmpty) return const [];
    return List.generate(
      3,
      (index) => titles[(railIndex + index) % titles.length],
      growable: false,
    );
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
