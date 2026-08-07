import '../../auth/data/auth_api_client.dart';
import '../../auth/data/firebase_auth_gateway.dart';
import '../domain/viewing_profile.dart';

abstract interface class ViewingProfileRepository {
  Future<ViewingProfile> get();
  Future<ViewingProfile> create({required String name});
  Future<ViewingProfile> update({required String name});
}

class HttpViewingProfileRepository implements ViewingProfileRepository {
  const HttpViewingProfileRepository(this._client, this._firebase);

  final AuthApiClient _client;
  final FirebaseAuthGateway _firebase;

  @override
  Future<ViewingProfile> get() async {
    final token = await _firebase.getIdToken(forceRefresh: true);
    final body = await _client.get('profile', bearerToken: token);
    return ViewingProfile.fromJson(body);
  }

  @override
  Future<ViewingProfile> create({required String name}) async {
    final token = await _firebase.getIdToken(forceRefresh: true);
    final body = await _client.post(
      'profile',
      {'name': name},
      bearerToken: token,
      acceptedStatuses: const {201},
    );
    return ViewingProfile.fromJson(body);
  }

  @override
  Future<ViewingProfile> update({required String name}) async {
    final token = await _firebase.getIdToken(forceRefresh: true);
    final body = await _client.patch('profile', {
      'name': name,
    }, bearerToken: token);
    return ViewingProfile.fromJson(body);
  }
}
