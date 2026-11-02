import 'dart:async';
import 'dart:developer' as developer;

import '../../auth/data/auth_api_client.dart';
import '../../auth/data/firebase_auth_gateway.dart';
import '../../auth/domain/auth_models.dart';
import '../../catalogue/domain/catalogue_models.dart';
import '../domain/discovery_models.dart';

abstract interface class DiscoveryRepository {
  Future<HomeDiscovery> home();

  /// The server-authoritative, newest published movies for Profile Entry.
  /// This intentionally does not reuse Home's mixed Recently Added rail.
  Future<List<CatalogueTitle>> profileEntryMovies();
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

enum DiscoveryFailureKind {
  offline,
  timeout,
  authentication,
  forbidden,
  missing,
  rateLimited,
  server,
  malformed,
  unexpected,
}

DiscoveryFailureKind classifyDiscoveryFailure(Object error) {
  if (error is TimeoutException) return DiscoveryFailureKind.timeout;
  if (error is FormatException) return DiscoveryFailureKind.malformed;
  if (error is! AuthApiException) return DiscoveryFailureKind.unexpected;
  if (error.code == 'NETWORK_OFFLINE') return DiscoveryFailureKind.offline;
  if (error.code == 'NETWORK_TIMEOUT') return DiscoveryFailureKind.timeout;
  return switch (error.statusCode) {
    401 => DiscoveryFailureKind.authentication,
    403 => DiscoveryFailureKind.forbidden,
    404 => DiscoveryFailureKind.missing,
    429 => DiscoveryFailureKind.rateLimited,
    final status? when status >= 500 => DiscoveryFailureKind.server,
    _ when error.code == 'INVALID_RESPONSE' => DiscoveryFailureKind.malformed,
    _ => DiscoveryFailureKind.unexpected,
  };
}

class HttpDiscoveryRepository implements DiscoveryRepository {
  const HttpDiscoveryRepository(this._client, this._firebase);

  final AuthApiClient _client;
  final FirebaseAuthGateway _firebase;

  Future<String> get _token => _firebase.getIdToken(forceRefresh: true);

  @override
  Future<HomeDiscovery> home() async {
    const path = 'discovery/home';
    final total = Stopwatch()..start();
    try {
      developer.log('request started', name: 'TOBY TV discovery');
      final token = Stopwatch()..start();
      final bearerToken = await _firebase.getIdToken();
      token.stop();
      developer.log(
        'token acquired elapsed=${token.elapsedMilliseconds}ms; '
        'network request started',
        name: 'TOBY TV discovery',
      );
      final network = Stopwatch()..start();
      final response = await _client.get(
        path,
        bearerToken: bearerToken,
        onResponseStatus: (status) {
          developer.log(
            'response status=$status elapsed=${total.elapsedMilliseconds}ms',
            name: 'TOBY TV discovery',
          );
        },
      );
      network.stop();
      developer.log(
        'response body elapsed=${network.elapsedMilliseconds}ms',
        name: 'TOBY TV discovery',
      );
      final mapping = Stopwatch()..start();
      final home = HomeDiscovery.fromJson(response);
      mapping.stop();
      developer.log(
        'mapping elapsed=${mapping.elapsedMilliseconds}ms; '
        'request completed total=${total.elapsedMilliseconds}ms',
        name: 'TOBY TV discovery',
      );
      return home;
    } on AuthApiException catch (error) {
      if (error.statusCode == 401) {
        try {
          final retryResponse = await _client.get(
            path,
            bearerToken: await _firebase.getIdToken(forceRefresh: true),
            onResponseStatus: _logHomeStatus,
          );
          return HomeDiscovery.fromJson(retryResponse);
        } on Object catch (retryError) {
          _logHomeFailure(retryError);
          rethrow;
        }
      }
      _logHomeFailure(error);
      rethrow;
    } on Object catch (error) {
      _logHomeFailure(error);
      rethrow;
    }
  }

  @override
  Future<List<CatalogueTitle>> profileEntryMovies() async {
    final response = await _client.get(
      'catalogue/profile-entry/movies',
      bearerToken: await _token,
    );
    return (response['items'] as List<dynamic>? ?? const [])
        .map((value) => CatalogueTitle.fromJson(value as Map<String, dynamic>))
        .toList(growable: false);
  }

  void _logHomeStatus(int status) =>
      developer.log('status=$status', name: 'TOBY TV discovery');

  void _logHomeFailure(Object error) => developer.log(
    'failure=${classifyDiscoveryFailure(error).name}',
    name: 'TOBY TV discovery',
  );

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
    final rawItems = response['items'];
    final rawCursor = response['nextCursor'];
    if (rawItems is! List<dynamic> ||
        (rawCursor != null && rawCursor is! String)) {
      throw const FormatException('Invalid catalogue search response.');
    }
    late final List<CatalogueTitle> items;
    try {
      items = rawItems
          .map(
            (value) => CatalogueTitle.fromJson(value as Map<String, dynamic>),
          )
          .toList(growable: false);
    } on Object {
      throw const FormatException('Invalid catalogue search response.');
    }
    return DiscoveryPage(items: items, nextCursor: rawCursor as String?);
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
