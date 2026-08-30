import '../../auth/data/auth_api_client.dart';
import '../../auth/data/firebase_auth_gateway.dart';
import '../../auth/domain/auth_models.dart';
import '../domain/playback_diagnostics.dart';
import '../domain/playback_session.dart';

abstract interface class PlaybackSessionRepository {
  Future<PlaybackSession> create({
    required String titleId,
    String? episodeId,
    PlaybackQuality quality = PlaybackQuality.auto,
  });
}

class HttpPlaybackSessionRepository implements PlaybackSessionRepository {
  const HttpPlaybackSessionRepository(this._client, this._firebase);

  final AuthApiClient _client;
  final FirebaseAuthGateway _firebase;

  @override
  Future<PlaybackSession> create({
    required String titleId,
    String? episodeId,
    PlaybackQuality quality = PlaybackQuality.auto,
  }) async {
    final String token;
    try {
      token = await _firebase.getIdToken(forceRefresh: true);
    } on AuthApiException catch (failure) {
      throw PlaybackDiagnosticException.fromApiFailure(
        PlaybackDiagnosticStage.firebaseTokenRefresh,
        failure,
      );
    } catch (_) {
      throw const PlaybackDiagnosticException(
        PlaybackDiagnosticStage.firebaseTokenRefresh,
        category: PlaybackDiagnosticCategory.unknown,
      );
    }

    int? responseStatus;
    final Map<String, dynamic> response;
    try {
      response = await _client.post(
        'playback/sessions',
        {
          'titleId': titleId,
          'episodeId': ?episodeId,
          'quality': quality.apiValue,
        },
        bearerToken: token,
        onResponseStatus: (status) => responseStatus = status,
      );
    } on AuthApiException catch (failure) {
      final stage = responseStatus == null
          ? PlaybackDiagnosticStage.sessionHttpRequest
          : failure.code == 'INVALID_RESPONSE'
          ? PlaybackDiagnosticStage.sessionJsonParse
          : PlaybackDiagnosticStage.sessionHttpResponse;
      throw PlaybackDiagnosticException.fromApiFailure(
        stage,
        failure,
        httpStatus: responseStatus,
      );
    } catch (_) {
      throw const PlaybackDiagnosticException(
        PlaybackDiagnosticStage.sessionHttpRequest,
        category: PlaybackDiagnosticCategory.unknown,
      );
    }

    try {
      return PlaybackSession.fromJson(response);
    } on FormatException {
      throw PlaybackDiagnosticException(
        PlaybackDiagnosticStage.sessionJsonParse,
        httpStatus: responseStatus,
      );
    }
  }
}
