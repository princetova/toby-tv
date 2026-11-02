import '../../auth/data/auth_api_client.dart';
import '../../auth/data/firebase_auth_gateway.dart';
import '../../auth/domain/auth_models.dart';
import '../domain/coming_soon_models.dart';

abstract interface class ComingSoonRepository {
  Future<List<UpcomingTitle>> load();
  Future<bool> setReminder(String titleId, bool enabled);
}

class HttpComingSoonRepository implements ComingSoonRepository {
  const HttpComingSoonRepository(this._client, this._firebase);

  final AuthApiClient _client;
  final FirebaseAuthGateway _firebase;

  @override
  Future<List<UpcomingTitle>> load() async {
    final response = await _authorized(
      (token) => _client.get('catalogue/coming-soon', bearerToken: token),
    );
    return (response['items'] as List<dynamic>? ?? const [])
        .map((item) => UpcomingTitle.fromJson(item as Map<String, dynamic>))
        .toList(growable: false);
  }

  @override
  Future<bool> setReminder(String titleId, bool enabled) async {
    final response = await _authorized(
      (token) => enabled
          ? _client.post(
              'catalogue/coming-soon/$titleId/reminder',
              const {},
              bearerToken: token,
              acceptedStatuses: const {200, 201},
            )
          : _client.delete(
              'catalogue/coming-soon/$titleId/reminder',
              bearerToken: token,
            ),
    );
    return response['reminded'] as bool? ?? enabled;
  }

  Future<T> _authorized<T>(Future<T> Function(String token) request) async {
    try {
      return await request(await _firebase.getIdToken());
    } on AuthApiException catch (error) {
      if (error.statusCode != 401) rethrow;
      return request(await _firebase.getIdToken(forceRefresh: true));
    }
  }
}
