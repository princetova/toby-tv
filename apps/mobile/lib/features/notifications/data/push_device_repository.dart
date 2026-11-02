import '../../auth/data/auth_api_client.dart';
import '../../auth/data/firebase_auth_gateway.dart';
import '../../auth/domain/auth_models.dart';

abstract interface class PushDeviceRepository {
  Future<void> register(String token);
  Future<void> unregister(String token);
}

class HttpPushDeviceRepository implements PushDeviceRepository {
  const HttpPushDeviceRepository(this._client, this._firebase);

  final AuthApiClient _client;
  final FirebaseAuthGateway _firebase;

  @override
  Future<void> register(String token) => _authorized((idToken) async {
    await _client.post(
      'notifications/devices',
      {'token': token, 'platform': 'ANDROID'},
      bearerToken: idToken,
      acceptedStatuses: const {200, 201},
    );
  });

  @override
  Future<void> unregister(String token) => _authorized((idToken) async {
    await _client.delete(
      'notifications/devices',
      bearerToken: idToken,
      body: {'token': token, 'platform': 'ANDROID'},
      acceptedStatuses: const {200, 204},
    );
  });

  Future<T> _authorized<T>(Future<T> Function(String token) request) async {
    try {
      return await request(await _firebase.getIdToken());
    } on AuthApiException catch (error) {
      if (error.statusCode != 401) rethrow;
      return request(await _firebase.getIdToken(forceRefresh: true));
    }
  }
}
