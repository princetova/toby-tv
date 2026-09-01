import '../../auth/data/auth_api_client.dart';
import '../../auth/data/firebase_auth_gateway.dart';
import '../../auth/domain/auth_models.dart';
import '../../catalogue/domain/catalogue_models.dart';
import '../domain/discovery_models.dart';

abstract interface class DiscoveryRepository {
  Future<HomeDiscovery> home();
  Future<DiscoveryPage<CatalogueTitle>> search({
    required String query,
    CatalogueKind? kind,
    String? genre,
    String? cursor,
    int limit = 20,
  });
  Future<DiscoveryPage<MyListItem>> myList({String? cursor, int limit = 20});
  Future<MyListItem> addToMyList(String titleId);
  Future<void> removeFromMyList(String titleId);
  Future<bool> isInMyList(String titleId);
  Future<DiscoveryPage<ContinueWatchingItem>> continueWatching({
    String? cursor,
    int limit = 20,
  });
  Future<ContinueWatchingItem?> progress(String titleId, {String? episodeId});
  Future<ContinueWatchingItem> saveProgress(
    String titleId, {
    String? episodeId,
    required Duration position,
    required Duration duration,
  });
  Future<void> removeProgress(String progressId);
}

class HttpDiscoveryRepository implements DiscoveryRepository {
  const HttpDiscoveryRepository(this._client, this._firebase);

  final AuthApiClient _client;
  final FirebaseAuthGateway _firebase;

  Future<String> get _token => _firebase.getIdToken(forceRefresh: true);

  @override
  Future<HomeDiscovery> home() async {
    const path = 'discovery/home';
    try {
      return HomeDiscovery.fromJson(
        await _client.get(path, bearerToken: await _firebase.getIdToken()),
      );
    } on AuthApiException catch (error) {
      if (error.statusCode != 401) rethrow;
      return HomeDiscovery.fromJson(
        await _client.get(
          path,
          bearerToken: await _firebase.getIdToken(forceRefresh: true),
        ),
      );
    }
  }

  @override
  Future<DiscoveryPage<CatalogueTitle>> search({
    required String query,
    CatalogueKind? kind,
    String? genre,
    String? cursor,
    int limit = 20,
  }) async {
    final parameters = <String, String>{'q': query, 'limit': '$limit'};
    if (kind != null) parameters['type'] = kind.apiValue;
    if (genre != null) parameters['genre'] = genre;
    if (cursor != null) parameters['cursor'] = cursor;
    final response = await _client.get(
      Uri(path: 'catalogue/search', queryParameters: parameters).toString(),
      bearerToken: await _token,
    );
    return DiscoveryPage(
      items: (response['items'] as List<dynamic>? ?? const [])
          .map(
            (value) => CatalogueTitle.fromJson(value as Map<String, dynamic>),
          )
          .toList(growable: false),
      nextCursor: response['nextCursor'] as String?,
    );
  }

  @override
  Future<DiscoveryPage<MyListItem>> myList({
    String? cursor,
    int limit = 20,
  }) async {
    final response = await _client.get(
      _pagePath('my-list', cursor, limit),
      bearerToken: await _token,
    );
    return DiscoveryPage(
      items: (response['items'] as List<dynamic>? ?? const [])
          .map((value) => MyListItem.fromJson(value as Map<String, dynamic>))
          .toList(growable: false),
      nextCursor: response['nextCursor'] as String?,
    );
  }

  @override
  Future<MyListItem> addToMyList(String titleId) async {
    return MyListItem.fromJson(
      await _client.post(
        'my-list/$titleId',
        const {},
        bearerToken: await _token,
        acceptedStatuses: const {200, 201},
      ),
    );
  }

  @override
  Future<void> removeFromMyList(String titleId) async {
    await _client.delete('my-list/$titleId', bearerToken: await _token);
  }

  @override
  Future<bool> isInMyList(String titleId) async {
    final response = await _client.get(
      'my-list/$titleId/status',
      bearerToken: await _token,
    );
    return response['isInMyList'] as bool? ?? false;
  }

  @override
  Future<DiscoveryPage<ContinueWatchingItem>> continueWatching({
    String? cursor,
    int limit = 20,
  }) async {
    final response = await _client.get(
      _pagePath('watch-progress', cursor, limit),
      bearerToken: await _token,
    );
    return DiscoveryPage(
      items: (response['items'] as List<dynamic>? ?? const [])
          .map(
            (value) =>
                ContinueWatchingItem.fromJson(value as Map<String, dynamic>),
          )
          .toList(growable: false),
      nextCursor: response['nextCursor'] as String?,
    );
  }

  @override
  Future<ContinueWatchingItem?> progress(
    String titleId, {
    String? episodeId,
  }) async {
    final path = Uri(
      path: 'watch-progress/titles/$titleId',
      queryParameters: episodeId == null ? null : {'episodeId': episodeId},
    ).toString();
    final response = await _client.get(path, bearerToken: await _token);
    return response['item'] is Map<String, dynamic>
        ? ContinueWatchingItem.fromJson(
            response['item'] as Map<String, dynamic>,
          )
        : null;
  }

  @override
  Future<ContinueWatchingItem> saveProgress(
    String titleId, {
    String? episodeId,
    required Duration position,
    required Duration duration,
  }) async => ContinueWatchingItem.fromJson(
    await _client.patch('watch-progress/titles/$titleId', {
      'episodeId': ?episodeId,
      'positionSeconds': position.inSeconds,
      'durationSeconds': duration.inSeconds.clamp(1, 2147483647),
    }, bearerToken: await _token),
  );

  @override
  Future<void> removeProgress(String progressId) async {
    await _client.delete(
      'watch-progress/$progressId',
      bearerToken: await _token,
    );
  }

  String _pagePath(String path, String? cursor, int limit) => Uri(
    path: path,
    queryParameters: {'limit': '$limit', 'cursor': ?cursor},
  ).toString();
}
