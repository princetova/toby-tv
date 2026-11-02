import '../../auth/data/auth_api_client.dart';
import '../../auth/data/firebase_auth_gateway.dart';
import '../../auth/domain/auth_models.dart';
import '../domain/public_profile.dart';

abstract interface class PublicProfileRepository {
  Future<PublicProfile> get(String publicProfileId);
}

class HttpPublicProfileRepository implements PublicProfileRepository {
  const HttpPublicProfileRepository(this._client, this._firebase);

  final AuthApiClient _client;
  final FirebaseAuthGateway _firebase;

  @override
  Future<PublicProfile> get(String publicProfileId) => _authorized(
    (token) async => PublicProfile.fromJson(
      await _client.get('profile/public/$publicProfileId', bearerToken: token),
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
