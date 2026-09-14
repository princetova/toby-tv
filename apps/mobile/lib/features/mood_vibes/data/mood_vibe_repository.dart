import '../../auth/data/auth_api_client.dart';
import '../../auth/data/firebase_auth_gateway.dart';
import '../../auth/domain/auth_models.dart';
import '../domain/mood_vibe_models.dart';

abstract interface class MoodVibeRepository {
  Future<List<MoodVibe>> enabledVocabulary();

  Future<MoodVibeTitlePage> titles(
    String vibeId, {
    String? cursor,
    int limit = 20,
  });

  Future<List<MoodVibe>> adminVocabulary();

  Future<MoodVibe> create({
    required String emoji,
    required String label,
    required String? description,
    required int displayOrder,
  });

  Future<MoodVibe> update(
    String vibeId, {
    required String emoji,
    required String label,
    required String? description,
    required bool enabled,
    required int displayOrder,
  });

  Future<AdminTitleMoodVibes> title(String titleId);

  Future<AdminTitleMoodVibes> replaceTitle(String titleId, Set<String> vibeIds);
}

class HttpMoodVibeRepository implements MoodVibeRepository {
  const HttpMoodVibeRepository(this._client, this._firebase);

  final AuthApiClient _client;
  final FirebaseAuthGateway _firebase;

  @override
  Future<List<MoodVibe>> enabledVocabulary() => _authorized((token) async {
    final response = await _client.getList('mood-vibes', bearerToken: token);
    return response
        .map((item) => MoodVibe.fromJson(item as Map<String, dynamic>))
        .toList(growable: false);
  });

  @override
  Future<MoodVibeTitlePage> titles(
    String vibeId, {
    String? cursor,
    int limit = 20,
  }) => _authorized((token) async {
    final query = <String, String>{'limit': '$limit'};
    if (cursor != null) query['cursor'] = cursor;
    final path = Uri(
      path: 'mood-vibes/$vibeId/titles',
      queryParameters: query,
    ).toString();
    return MoodVibeTitlePage.fromJson(
      await _client.get(path, bearerToken: token),
    );
  });

  @override
  Future<List<MoodVibe>> adminVocabulary() => _authorized((token) async {
    final response = await _client.getList(
      'admin/catalogue/discovery/mood-vibes',
      bearerToken: token,
    );
    return response
        .map((item) => MoodVibe.fromJson(item as Map<String, dynamic>))
        .toList(growable: false);
  });

  @override
  Future<MoodVibe> create({
    required String emoji,
    required String label,
    required String? description,
    required int displayOrder,
  }) => _authorized(
    (token) async => MoodVibe.fromJson(
      await _client.post(
        'admin/catalogue/discovery/mood-vibes',
        {
          'emoji': emoji,
          'label': label,
          if (description?.isNotEmpty ?? false) 'description': description,
          'displayOrder': displayOrder,
        },
        bearerToken: token,
        acceptedStatuses: const {200, 201},
      ),
    ),
  );

  @override
  Future<MoodVibe> update(
    String vibeId, {
    required String emoji,
    required String label,
    required String? description,
    required bool enabled,
    required int displayOrder,
  }) => _authorized(
    (token) async => MoodVibe.fromJson(
      await _client.patch(
        'admin/catalogue/discovery/mood-vibes/$vibeId',
        {
          'emoji': emoji,
          'label': label,
          'description': description ?? '',
          'enabled': enabled,
          'displayOrder': displayOrder,
        },
        bearerToken: token,
        acceptedStatuses: const {200, 201},
      ),
    ),
  );

  @override
  Future<AdminTitleMoodVibes> title(String titleId) => _authorized(
    (token) async => AdminTitleMoodVibes.fromJson(
      await _client.get(
        'admin/catalogue/discovery/mood-vibes/titles/$titleId',
        bearerToken: token,
      ),
    ),
  );

  @override
  Future<AdminTitleMoodVibes> replaceTitle(
    String titleId,
    Set<String> vibeIds,
  ) => _authorized(
    (token) async => AdminTitleMoodVibes.fromJson(
      await _client.patch(
        'admin/catalogue/discovery/mood-vibes/titles/$titleId',
        {'vibeIds': vibeIds.toList(growable: false)},
        bearerToken: token,
        acceptedStatuses: const {200, 201},
      ),
    ),
  );

  Future<T> _authorized<T>(Future<T> Function(String token) request) async {
    try {
      return await request(await _firebase.getIdToken());
    } on AuthApiException catch (error) {
      if (error.statusCode != 401) rethrow;
      return request(await _firebase.getIdToken(forceRefresh: true));
    }
  }
}
