enum DownloadFailureCode {
  authUnavailable('AUTH_UNAVAILABLE'),
  sessionRequestFailed('SESSION_REQUEST_FAILED'),
  sessionUnauthorized('SESSION_UNAUTHORIZED'),
  sessionForbidden('SESSION_FORBIDDEN'),
  sessionNotFound('SESSION_NOT_FOUND'),
  sessionServerError('SESSION_SERVER_ERROR'),
  sessionResponseInvalid('SESSION_RESPONSE_INVALID'),
  renditionPreparing('RENDITION_PREPARING'),
  renditionPreparingTimeout('RENDITION_PREPARING_TIMEOUT'),
  renditionUnavailable('RENDITION_UNAVAILABLE'),
  renditionPreparationFailed('RENDITION_PREPARATION_FAILED'),
  signedUrlInvalid('SIGNED_URL_INVALID'),
  transferDnsFailed('TRANSFER_DNS_FAILED'),
  transferConnectTimeout('TRANSFER_CONNECT_TIMEOUT'),
  transferTlsFailed('TRANSFER_TLS_FAILED'),
  transferConnectionReset('TRANSFER_CONNECTION_RESET'),
  transferConnectionClosed('TRANSFER_CONNECTION_CLOSED'),
  transferStreamAborted('TRANSFER_STREAM_ABORTED'),
  transferHttpClientFailed('TRANSFER_HTTP_CLIENT_FAILED'),
  transferSocketFailed('TRANSFER_SOCKET_FAILED'),
  transferConnectionFailed('TRANSFER_CONNECTION_FAILED'),
  transferHttp401('TRANSFER_HTTP_401'),
  transferHttp403('TRANSFER_HTTP_403'),
  transferHttp404('TRANSFER_HTTP_404'),
  transferHttp5xx('TRANSFER_HTTP_5XX'),
  transferHttpError('TRANSFER_HTTP_ERROR'),
  transferLengthMismatch('TRANSFER_LENGTH_MISMATCH'),
  localFileOpenFailed('LOCAL_FILE_OPEN_FAILED'),
  localFileWriteFailed('LOCAL_FILE_WRITE_FAILED'),
  localFilePromotionFailed('LOCAL_FILE_PROMOTION_FAILED'),
  manifestWriteFailed('MANIFEST_WRITE_FAILED'),
  unknownDownloadFailure('UNKNOWN_DOWNLOAD_FAILURE');

  const DownloadFailureCode(this.wireValue);

  final String wireValue;

  static DownloadFailureCode? tryParse(String? value) {
    for (final code in values) {
      if (code.wireValue == value) return code;
    }
    return null;
  }
}

class DownloadDiagnosticException implements Exception {
  const DownloadDiagnosticException({
    required this.code,
    required this.message,
    this.detail,
  });

  final DownloadFailureCode code;
  final String message;
  final String? detail;
}

String redactDownloadUri(Uri uri) => Uri(
  scheme: uri.scheme,
  host: uri.host,
  port: uri.hasPort ? uri.port : null,
  path: uri.path,
).toString();
