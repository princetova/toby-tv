import '../../auth/data/auth_api_client.dart';
import '../../auth/data/firebase_auth_gateway.dart';
import '../../auth/domain/auth_models.dart';
import '../domain/download_session.dart';

abstract interface class DownloadSessionRepository {
  Future<DownloadSession> create({
    required String titleId,
    required DownloadQuality quality,
  });
}

class HttpDownloadSessionRepository implements DownloadSessionRepository {
  const HttpDownloadSessionRepository(this._client, this._firebase);

  final AuthApiClient _client;
  final FirebaseAuthGateway _firebase;

  @override
  Future<DownloadSession> create({
    required String titleId,
    required DownloadQuality quality,
  }) async {
    final token = await _firebase.getIdToken(forceRefresh: true);
    final response = await _client.post('downloads/sessions', {
      'titleId': titleId,
      'quality': quality.apiValue,
    }, bearerToken: token);
    try {
      return DownloadSession.fromJson(response);
    } on FormatException {
      throw const AuthApiException(
        code: 'INVALID_RESPONSE',
        message: 'TOBY TV received an unexpected server response.',
      );
    }
  }
}
