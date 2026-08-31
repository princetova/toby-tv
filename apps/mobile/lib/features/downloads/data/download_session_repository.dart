import '../../auth/data/auth_api_client.dart';
import '../../auth/data/firebase_auth_gateway.dart';
import '../../auth/domain/auth_models.dart';
import '../domain/download_diagnostics.dart';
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
    final String token;
    try {
      token = await _firebase.getIdToken(forceRefresh: true);
    } catch (_) {
      throw const DownloadDiagnosticException(
        code: DownloadFailureCode.authUnavailable,
        message: 'Your session could not be verified. Sign in and try again.',
      );
    }

    final Map<String, dynamic> response;
    try {
      response = await _client.post('downloads/sessions', {
        'titleId': titleId,
        'quality': quality.apiValue,
      }, bearerToken: token);
    } on AuthApiException catch (error) {
      throw DownloadDiagnosticException(
        code: _sessionFailureCode(error),
        message: _sessionFailureMessage(error),
      );
    }
    final DownloadSession session;
    try {
      session = DownloadSession.fromJson(response);
    } on FormatException {
      throw DownloadDiagnosticException(
        code: response['status'] == 'READY'
            ? DownloadFailureCode.signedUrlInvalid
            : DownloadFailureCode.sessionResponseInvalid,
        message: 'TOBY TV received an invalid download response. Try again.',
      );
    }
    if (session.quality != quality) {
      throw const DownloadDiagnosticException(
        code: DownloadFailureCode.sessionResponseInvalid,
        message: 'TOBY TV received an invalid download response. Try again.',
      );
    }
    return session;
  }

  DownloadFailureCode _sessionFailureCode(AuthApiException error) {
    if (error.code == 'INVALID_RESPONSE') {
      return DownloadFailureCode.sessionResponseInvalid;
    }
    return switch (error.statusCode) {
      401 => DownloadFailureCode.sessionUnauthorized,
      403 => DownloadFailureCode.sessionForbidden,
      404 => DownloadFailureCode.sessionNotFound,
      final status? when status >= 500 =>
        DownloadFailureCode.sessionServerError,
      _ => DownloadFailureCode.sessionRequestFailed,
    };
  }

  String _sessionFailureMessage(AuthApiException error) {
    return switch (error.statusCode) {
      401 => 'Your session expired. Sign in and try again.',
      403 => 'This account cannot download this title.',
      404 => 'This download is not available.',
      final status? when status >= 500 =>
        'The download service is temporarily unavailable. Try again.',
      _ => 'The download request could not be completed. Try again.',
    };
  }
}
