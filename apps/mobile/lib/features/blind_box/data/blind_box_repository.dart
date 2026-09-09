import '../../auth/data/auth_api_client.dart';
import '../../auth/data/firebase_auth_gateway.dart';
import '../../auth/domain/auth_models.dart';
import '../domain/blind_box_models.dart';

abstract interface class BlindBoxRepository {
  Future<BlindBoxPick> pick(BlindBoxMood mood);
}

class HttpBlindBoxRepository implements BlindBoxRepository {
  const HttpBlindBoxRepository(this._client, this._firebase);

  final AuthApiClient _client;
  final FirebaseAuthGateway _firebase;

  @override
  Future<BlindBoxPick> pick(BlindBoxMood mood) => _authorized(
    (token) async => BlindBoxPick.fromJson(
      await _client.post(
        'blind-box/pick',
        {'mood': mood.apiValue},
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
