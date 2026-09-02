import '../../auth/data/auth_api_client.dart';
import '../../auth/data/firebase_auth_gateway.dart';
import '../../auth/domain/auth_models.dart';
import '../domain/viewing_profile.dart';

abstract interface class ViewingProfileRepository {
  Future<ViewingProfile> get();
  Future<ViewingProfile> create({required String name});
  Future<ViewingProfile> update({required String name, String? bio});
}

class HttpViewingProfileRepository implements ViewingProfileRepository {
  const HttpViewingProfileRepository(this._client, this._firebase);

  final AuthApiClient _client;
  final FirebaseAuthGateway _firebase;

  @override
  Future<ViewingProfile> get() async {
    final body = await _withTokenRefresh(
      (token) => _client.get('profile', bearerToken: token),
    );
    return ViewingProfile.fromJson(body);
  }

  @override
  Future<ViewingProfile> create({required String name}) async {
    final body = await _withTokenRefresh(
      (token) => _client.post(
        'profile',
        {'name': name},
        bearerToken: token,
        acceptedStatuses: const {201},
      ),
    );
    return ViewingProfile.fromJson(body);
  }

  @override
  Future<ViewingProfile> update({required String name, String? bio}) async {
    final body = await _withTokenRefresh(
      (token) => _client.patch('profile', {
        'name': name,
        'bio': bio,
      }, bearerToken: token),
    );
    return ViewingProfile.fromJson(body);
  }

  Future<T> _withTokenRefresh<T>(
    Future<T> Function(String token) request,
  ) async {
    try {
      return await request(await _firebase.getIdToken());
    } on AuthApiException catch (error) {
      if (error.statusCode != 401) rethrow;
      return request(await _firebase.getIdToken(forceRefresh: true));
    }
  }
}
