import '../../auth/data/auth_api_client.dart';
import '../../auth/data/firebase_auth_gateway.dart';
import '../../auth/domain/auth_models.dart';
import '../domain/catalogue_models.dart';

abstract interface class CatalogueRepository {
  Future<CataloguePage> browse({
    CatalogueKind? kind,
    String? genre,
    String? cursor,
    int limit = 20,
  });
  Future<CatalogueTitle> movie(String slug);
  Future<CatalogueTitle> series(String slug);
  Future<List<CatalogueSeason>> seasons(String seriesSlug);
  Future<List<CatalogueEpisode>> episodes(String seriesSlug, int seasonNumber);
  Future<CatalogueEpisode> episode(
    String seriesSlug,
    int seasonNumber,
    int episodeNumber,
  );
}

class HttpCatalogueRepository implements CatalogueRepository {
  const HttpCatalogueRepository(this._client, this._firebase);

  final AuthApiClient _client;
  final FirebaseAuthGateway _firebase;

  Future<String> get _token => _firebase.getIdToken(forceRefresh: true);

  @override
  Future<CataloguePage> browse({
    CatalogueKind? kind,
    String? genre,
    String? cursor,
    int limit = 20,
  }) async {
    final query = <String, String>{'limit': '$limit'};
    if (kind != null) query['type'] = kind.apiValue;
    if (genre != null) query['genre'] = genre;
    if (cursor != null) query['cursor'] = cursor;
    final path = Uri(path: 'catalogue', queryParameters: query).toString();
    return CataloguePage.fromJson(
      await _client.get(path, bearerToken: await _token),
    );
  }

  @override
  Future<CatalogueTitle> movie(String slug) async {
    final path = 'catalogue/movies/$slug';
    try {
      return CatalogueTitle.fromJson(
        await _client.get(path, bearerToken: await _firebase.getIdToken()),
      );
    } on AuthApiException catch (error) {
      if (error.statusCode != 401) rethrow;
      return CatalogueTitle.fromJson(
        await _client.get(
          path,
          bearerToken: await _firebase.getIdToken(forceRefresh: true),
        ),
      );
    }
  }

  @override
  Future<CatalogueTitle> series(String slug) async => CatalogueTitle.fromJson(
    await _client.get('catalogue/series/$slug', bearerToken: await _token),
  );

  @override
  Future<List<CatalogueSeason>> seasons(String seriesSlug) async {
    final response = await _client.get(
      'catalogue/series/$seriesSlug/seasons',
      bearerToken: await _token,
    );
    return (response['items'] as List<dynamic>? ?? const [])
        .map((value) => CatalogueSeason.fromJson(value as Map<String, dynamic>))
        .toList(growable: false);
  }

  @override
  Future<List<CatalogueEpisode>> episodes(
    String seriesSlug,
    int seasonNumber,
  ) async {
    final response = await _client.get(
      'catalogue/series/$seriesSlug/seasons/$seasonNumber/episodes',
      bearerToken: await _token,
    );
    return (response['items'] as List<dynamic>? ?? const [])
        .map(
          (value) => CatalogueEpisode.fromJson(value as Map<String, dynamic>),
        )
        .toList(growable: false);
  }

  @override
  Future<CatalogueEpisode> episode(
    String seriesSlug,
    int seasonNumber,
    int episodeNumber,
  ) async => CatalogueEpisode.fromJson(
    await _client.get(
      'catalogue/series/$seriesSlug/seasons/$seasonNumber/episodes/$episodeNumber',
      bearerToken: await _token,
    ),
  );
}
