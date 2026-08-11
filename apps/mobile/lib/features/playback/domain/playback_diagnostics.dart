import '../../auth/domain/auth_models.dart';

enum PlaybackDiagnosticStage {
  firebaseTokenRefresh('FIREBASE_TOKEN_REFRESH'),
  sessionHttpRequest('SESSION_HTTP_REQUEST'),
  sessionHttpResponse('SESSION_HTTP_RESPONSE'),
  sessionJsonParse('SESSION_JSON_PARSE'),
  sessionExpired('SESSION_EXPIRED'),
  hlsControllerInitialize('HLS_CONTROLLER_INITIALIZE'),
  hlsPlay('HLS_PLAY'),
  progressRestore('PROGRESS_RESTORE');

  const PlaybackDiagnosticStage(this.code);

  final String code;
}

enum PlaybackDiagnosticCategory {
  authentication('AUTH'),
  network('NETWORK'),
  timeout('TIMEOUT'),
  invalidResponse('INVALID_RESPONSE'),
  controller('CONTROLLER'),
  unknown('UNKNOWN');

  const PlaybackDiagnosticCategory(this.code);

  final String code;
}

class PlaybackDiagnosticException implements Exception {
  const PlaybackDiagnosticException(
    this.stage, {
    this.httpStatus,
    this.category,
  });

  factory PlaybackDiagnosticException.fromApiFailure(
    PlaybackDiagnosticStage stage,
    AuthApiException failure, {
    int? httpStatus,
  }) {
    return PlaybackDiagnosticException(
      stage,
      httpStatus: _safeHttpStatus(httpStatus),
      category: httpStatus == null ? _categoryForApiCode(failure.code) : null,
    );
  }

  final PlaybackDiagnosticStage stage;
  final int? httpStatus;
  final PlaybackDiagnosticCategory? category;

  String get safeCode {
    final status = httpStatus?.toString() ?? category?.code;
    return status == null ? stage.code : '${stage.code} ($status)';
  }

  @override
  String toString() => safeCode;
}

int? _safeHttpStatus(int? value) =>
    value != null && value >= 100 && value <= 599 ? value : null;

PlaybackDiagnosticCategory _categoryForApiCode(String code) => switch (code) {
  'NETWORK_TIMEOUT' => PlaybackDiagnosticCategory.timeout,
  'NETWORK_ERROR' => PlaybackDiagnosticCategory.network,
  'INVALID_RESPONSE' => PlaybackDiagnosticCategory.invalidResponse,
  'UNAUTHORIZED' ||
  'EMAIL_NOT_VERIFIED' => PlaybackDiagnosticCategory.authentication,
  _ => PlaybackDiagnosticCategory.unknown,
};
