enum CatalogueKind {
  movie,
  series;

  String get apiValue => name;
  String get label => this == movie ? 'Movies' : 'Series';

  static CatalogueKind fromJson(String value) =>
      value.toUpperCase() == 'SERIES' ? series : movie;
}

class CatalogueGenre {
  const CatalogueGenre({required this.name, required this.slug});

  factory CatalogueGenre.fromJson(Map<String, dynamic> json) => CatalogueGenre(
    name: json['name'] as String,
    slug: json['slug'] as String,
  );

  final String name;
  final String slug;
}

class CatalogueTitle {
  const CatalogueTitle({
    required this.id,
    required this.kind,
    required this.title,
    required this.slug,
    required this.synopsis,
    required this.releaseYear,
    required this.maturityRating,
    required this.genres,
    this.runtimeMinutes,
    this.posterRef,
    this.backdropRef,
    this.artworkExpiresAt,
    this.posterArtworkExpiresAt,
    this.backdropArtworkExpiresAt,
    this.playbackAvailable = false,
    this.licenceName,
    this.attributionText,
    this.rightsSourceUrl,
    this.availableFrom,
    this.availableUntil,
  });

  factory CatalogueTitle.fromJson(Map<String, dynamic> json) => CatalogueTitle(
    id: json['id'] as String,
    kind: CatalogueKind.fromJson(json['kind'] as String),
    title: json['title'] as String,
    slug: json['slug'] as String,
    synopsis: json['synopsis'] as String,
    releaseYear: json['releaseYear'] as int,
    maturityRating: json['maturityRating'] as String,
    runtimeMinutes: json['runtimeMinutes'] as int?,
    posterRef: json['posterRef'] as String?,
    backdropRef: json['backdropRef'] as String?,
    artworkExpiresAt: DateTime.tryParse(
      json['artworkExpiresAt'] as String? ?? '',
    ),
    posterArtworkExpiresAt: DateTime.tryParse(
      json['posterArtworkExpiresAt'] as String? ??
          json['artworkExpiresAt'] as String? ??
          '',
    ),
    backdropArtworkExpiresAt: DateTime.tryParse(
      json['backdropArtworkExpiresAt'] as String? ??
          json['artworkExpiresAt'] as String? ??
          '',
    ),
    playbackAvailable: json['playbackAvailable'] as bool? ?? false,
    licenceName: json['licenceName'] as String?,
    attributionText: json['attributionText'] as String?,
    rightsSourceUrl: json['rightsSourceUrl'] as String?,
    availableFrom: _date(json['availableFrom']),
    availableUntil: _date(json['availableUntil']),
    genres: (json['genres'] as List<dynamic>? ?? const [])
        .map((value) => CatalogueGenre.fromJson(value as Map<String, dynamic>))
        .toList(growable: false),
  );

  final String id;
  final CatalogueKind kind;
  final String title;
  final String slug;
  final String synopsis;
  final int releaseYear;
  final String maturityRating;
  final int? runtimeMinutes;
  final String? posterRef;
  final String? backdropRef;
  final DateTime? artworkExpiresAt;
  final DateTime? posterArtworkExpiresAt;
  final DateTime? backdropArtworkExpiresAt;
  final bool playbackAvailable;
  final String? licenceName;
  final String? attributionText;
  final String? rightsSourceUrl;
  final DateTime? availableFrom;
  final DateTime? availableUntil;
  final List<CatalogueGenre> genres;
}

class CataloguePage {
  const CataloguePage({
    required this.items,
    required this.genres,
    this.nextCursor,
  });

  factory CataloguePage.fromJson(Map<String, dynamic> json) => CataloguePage(
    items: (json['items'] as List<dynamic>? ?? const [])
        .map((value) => CatalogueTitle.fromJson(value as Map<String, dynamic>))
        .toList(growable: false),
    genres: (json['genres'] as List<dynamic>? ?? const [])
        .map((value) => CatalogueGenre.fromJson(value as Map<String, dynamic>))
        .toList(growable: false),
    nextCursor: json['nextCursor'] as String?,
  );

  final List<CatalogueTitle> items;
  final List<CatalogueGenre> genres;
  final String? nextCursor;
}

class CatalogueSeason {
  const CatalogueSeason({
    required this.id,
    required this.seasonNumber,
    required this.title,
    required this.episodeCount,
    this.synopsis,
    this.posterRef,
    this.availableFrom,
    this.availableUntil,
  });

  factory CatalogueSeason.fromJson(Map<String, dynamic> json) =>
      CatalogueSeason(
        id: json['id'] as String,
        seasonNumber: json['seasonNumber'] as int,
        title: json['title'] as String,
        synopsis: json['synopsis'] as String?,
        posterRef: json['posterRef'] as String?,
        episodeCount: json['episodeCount'] as int,
        availableFrom: _date(json['availableFrom']),
        availableUntil: _date(json['availableUntil']),
      );

  final String id;
  final int seasonNumber;
  final String title;
  final String? synopsis;
  final String? posterRef;
  final int episodeCount;
  final DateTime? availableFrom;
  final DateTime? availableUntil;
}

class CatalogueEpisode {
  const CatalogueEpisode({
    required this.id,
    required this.seasonNumber,
    required this.episodeNumber,
    required this.title,
    required this.synopsis,
    required this.runtimeMinutes,
    required this.isAvailable,
    this.playbackAvailable = false,
    this.artworkRef,
    this.artworkExpiresAt,
    this.availableFrom,
    this.availableUntil,
  });

  factory CatalogueEpisode.fromJson(Map<String, dynamic> json) =>
      CatalogueEpisode(
        id: json['id'] as String,
        seasonNumber: json['seasonNumber'] as int,
        episodeNumber: json['episodeNumber'] as int,
        title: json['title'] as String,
        synopsis: json['synopsis'] as String,
        runtimeMinutes: json['runtimeMinutes'] as int,
        artworkRef: json['artworkRef'] as String?,
        artworkExpiresAt: DateTime.tryParse(
          json['artworkExpiresAt'] as String? ?? '',
        ),
        isAvailable: json['isAvailable'] as bool? ?? true,
        playbackAvailable: json['playbackAvailable'] as bool? ?? false,
        availableFrom: _date(json['availableFrom']),
        availableUntil: _date(json['availableUntil']),
      );

  final String id;
  final int seasonNumber;
  final int episodeNumber;
  final String title;
  final String synopsis;
  final int runtimeMinutes;
  final String? artworkRef;
  final DateTime? artworkExpiresAt;
  final bool isAvailable;
  final bool playbackAvailable;
  final DateTime? availableFrom;
  final DateTime? availableUntil;
}

DateTime? _date(dynamic value) =>
    value is String ? DateTime.tryParse(value) : null;
