import '../../auth/data/auth_api_client.dart';
import '../../auth/data/firebase_auth_gateway.dart';
import '../../auth/domain/auth_models.dart';
import '../../chat_requests/domain/chat_request_models.dart';
import '../domain/profile_block_models.dart';

abstract interface class ProfileBlockRepository {
  Future<BlockedProfilePage> list({String? cursor});
  Future<ChatRelationship> block(String publicProfileId);
  Future<ChatRelationship> unblock(String publicProfileId);
}

class HttpProfileBlockRepository implements ProfileBlockRepository {
  const HttpProfileBlockRepository(this._client, this._firebase);

  final AuthApiClient _client;
  final FirebaseAuthGateway _firebase;

  @override
  Future<BlockedProfilePage> list({String? cursor}) => _authorized(
    (token) async => BlockedProfilePage.fromJson(
      await _client.get(
        Uri(
          path: 'profile-blocks',
          queryParameters: {'limit': '20', 'cursor': ?cursor},
        ).toString(),
        bearerToken: token,
      ),
    ),
  );

  @override
  Future<ChatRelationship> block(String publicProfileId) => _authorized(
    (token) async => ChatRelationship.fromJson(
      await _client.post(
        'profile-blocks/${Uri.encodeComponent(publicProfileId)}',
        const {},
        bearerToken: token,
        acceptedStatuses: const {200, 201},
      ),
    ),
  );

  @override
  Future<ChatRelationship> unblock(String publicProfileId) => _authorized(
    (token) async => ChatRelationship.fromJson(
      await _client.delete(
        'profile-blocks/${Uri.encodeComponent(publicProfileId)}',
        bearerToken: token,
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
