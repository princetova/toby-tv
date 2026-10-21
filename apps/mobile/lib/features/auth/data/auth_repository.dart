import '../domain/auth_models.dart';
import 'auth_api_client.dart';

class AuthRepository {
  const AuthRepository(this._client);

  final AuthApiClient _client;

  Future<AuthUser> syncProfile({
    required String idToken,
    required String displayName,
    required bool marketingOptIn,
  }) async {
    final body = await _client.post(
      'auth/profile',
      {
        'displayName': displayName,
        'acceptsTerms': true,
        'marketingOptIn': marketingOptIn,
      },
      bearerToken: idToken,
      acceptedStatuses: const {201},
    );
    return AuthUser.fromJson(body);
  }

  Future<AuthUser> getCurrentUser(
    String idToken, {
    void Function(int statusCode)? onResponseStatus,
  }) async {
    final body = await _client.get(
      'auth/me',
      bearerToken: idToken,
      onResponseStatus: onResponseStatus,
    );
    return AuthUser.fromJson(body);
  }

  Future<void> deleteAccount(String idToken) async {
    await _client.delete(
      'auth/account',
      bearerToken: idToken,
      body: const {'confirmation': 'DELETE'},
    );
  }
}
