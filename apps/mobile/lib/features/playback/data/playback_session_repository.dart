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
    String? subtitleTrackId,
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
    String? subtitleTrackId,
  }) async {
    final body = {
      'titleId': titleId,
      'episodeId': ?episodeId,
      'quality': quality.apiValue,
      'subtitleTrackId': ?subtitleTrackId,
    };
    int? responseStatus;
    late final Map<String, dynamic> response;
    final token = await _idToken();
    try {
      response = await _client.post(
        'playback/sessions',
        body,
        bearerToken: token,
        onResponseStatus: (status) => responseStatus = status,
      );
    } on AuthApiException catch (failure) {
      if (failure.statusCode != 401) {
        _throwRequestFailure(failure, responseStatus);
      }
      final refreshedToken = await _idToken(forceRefresh: true);
      responseStatus = null;
      try {
        response = await _client.post(
          'playback/sessions',
          body,
          bearerToken: refreshedToken,
          onResponseStatus: (status) => responseStatus = status,
        );
      } on AuthApiException catch (retryFailure) {
        _throwRequestFailure(retryFailure, responseStatus);
      } catch (_) {
        throw const PlaybackDiagnosticException(
          PlaybackDiagnosticStage.sessionHttpRequest,
          category: PlaybackDiagnosticCategory.unknown,
        );
      }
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

  Future<String> _idToken({bool forceRefresh = false}) async {
    try {
      return await _firebase.getIdToken(forceRefresh: forceRefresh);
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
  }

  Never _throwRequestFailure(AuthApiException failure, int? responseStatus) {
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
  }
}
