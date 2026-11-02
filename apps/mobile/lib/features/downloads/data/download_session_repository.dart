import 'dart:developer' as developer;

import '../../auth/data/auth_api_client.dart';
import '../../auth/data/firebase_auth_gateway.dart';
import '../../auth/domain/auth_models.dart';
import '../domain/download_diagnostics.dart';
import '../domain/download_session.dart';

abstract interface class DownloadSessionRepository {
  Future<DownloadSession> create({
    String? titleId,
    String? episodeId,
    required DownloadQuality quality,
  });
}

class HttpDownloadSessionRepository implements DownloadSessionRepository {
  const HttpDownloadSessionRepository(this._client, this._firebase);

  final AuthApiClient _client;
  final FirebaseAuthGateway _firebase;

  @override
  Future<DownloadSession> create({
    String? titleId,
    String? episodeId,
    required DownloadQuality quality,
  }) async {
    if ((titleId == null) == (episodeId == null)) {
      throw const DownloadDiagnosticException(
        code: DownloadFailureCode.sessionResponseInvalid,
        message: 'TOBY TV could not identify this download. Try again.',
      );
    }
    final body = {
      'titleId': ?titleId,
      'episodeId': ?episodeId,
      'quality': quality.apiValue,
    };
    _log(
      'session request started; target=${episodeId == null ? 'movie' : 'episode'}; quality=${quality.apiValue}',
    );
    late final Map<String, dynamic> response;
    try {
      response = await _client.post(
        'downloads/sessions',
        body,
        bearerToken: await _idToken(),
        onResponseStatus: _logSessionStatus,
      );
    } on AuthApiException catch (error) {
      _logSessionFailure(error);
      if (error.statusCode != 401) throw _sessionFailure(error);
      try {
        response = await _client.post(
          'downloads/sessions',
          body,
          bearerToken: await _idToken(forceRefresh: true),
          onResponseStatus: _logSessionStatus,
        );
      } on AuthApiException catch (retryError) {
        _logSessionFailure(retryError);
        throw _sessionFailure(retryError);
      }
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
    _log(
      'session result=${session.status.name}; quality=${session.quality.apiValue}',
    );
    return session;
  }

  void _logSessionStatus(int status) => developer.log(
    'session response status=$status',
    name: 'TOBY TV download',
  );

  void _logSessionFailure(AuthApiException error) {
    final status = error.statusCode?.toString() ?? 'network';
    developer.log(
      'failure phase=session; status=$status; code=${error.code}; '
      'message=${_safeMessage(error.message)}',
      name: 'TOBY TV download',
    );
  }

  void _log(String message) => developer.log(message, name: 'TOBY TV download');

  Future<String> _idToken({bool forceRefresh = false}) async {
    try {
      return await _firebase.getIdToken(forceRefresh: forceRefresh);
    } catch (_) {
      throw const DownloadDiagnosticException(
        code: DownloadFailureCode.authUnavailable,
        message: 'Your session could not be verified. Sign in and try again.',
      );
    }
  }

  DownloadDiagnosticException _sessionFailure(AuthApiException error) =>
      DownloadDiagnosticException(
        code: _sessionFailureCode(error),
        message: _sessionFailureMessage(error),
        detail:
            'API status=${error.statusCode ?? 'network'}; '
            'code=${error.code}; message=${_safeMessage(error.message)}',
      );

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
      400 || 409 || 422 => _safeMessage(error.message),
      429 => 'Too many download requests. Wait a moment and try again.',
      final status? when status >= 500 =>
        'The download service is temporarily unavailable. Try again.',
      _ => 'The download request could not be completed. Try again.',
    };
  }

  String _safeMessage(String message) {
    final withoutUrls = message.replaceAll(RegExp(r'https?://\S+'), '<url>');
    final normalized = withoutUrls.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();
    return normalized.length <= 180 ? normalized : normalized.substring(0, 180);
  }
}
