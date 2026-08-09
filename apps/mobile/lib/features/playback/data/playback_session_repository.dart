import '../../auth/data/auth_api_client.dart';
import '../../auth/data/firebase_auth_gateway.dart';
import '../domain/playback_session.dart';

abstract interface class PlaybackSessionRepository {
  Future<PlaybackSession> create({required String titleId, String? episodeId});
}

class HttpPlaybackSessionRepository implements PlaybackSessionRepository {
  const HttpPlaybackSessionRepository(this._client, this._firebase);

  final AuthApiClient _client;
  final FirebaseAuthGateway _firebase;

  @override
  Future<PlaybackSession> create({
    required String titleId,
    String? episodeId,
  }) async {
    final token = await _firebase.getIdToken(forceRefresh: true);
    final response = await _client.post('playback/sessions', {
      'titleId': titleId,
      'episodeId': ?episodeId,
    }, bearerToken: token);
    return PlaybackSession.fromJson(response);
  }
}
