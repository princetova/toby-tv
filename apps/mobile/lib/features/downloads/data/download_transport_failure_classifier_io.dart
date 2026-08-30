import 'dart:io';

import '../domain/download_diagnostics.dart';
import 'download_transport_failure.dart';
import 'download_transport_failure_classifier_base.dart';

DownloadTransportFailure classifyDownloadTransportFailure(
  Object error, {
  required DownloadTransferPhase phase,
}) {
  if (error is TlsException) {
    final type = error is HandshakeException
        ? 'HandshakeException'
        : error is CertificateException
        ? 'CertificateException'
        : 'TlsException';
    return DownloadTransportFailure(
      code: DownloadFailureCode.transferTlsFailed,
      detail: safeDownloadDiagnosticDetail(type, error.message),
    );
  }
  if (error is SocketException) {
    return DownloadTransportFailure(
      code: classifyMessageBasedTransportFailure(
        error.message,
        fallback: DownloadFailureCode.transferSocketFailed,
      ),
      detail: safeDownloadDiagnosticDetail('SocketException', error.message),
    );
  }
  if (error is HttpException) {
    return DownloadTransportFailure(
      code: classifyMessageBasedTransportFailure(
        error.message,
        fallback: phase == DownloadTransferPhase.streaming
            ? DownloadFailureCode.transferStreamAborted
            : DownloadFailureCode.transferHttpClientFailed,
      ),
      detail: safeDownloadDiagnosticDetail('HttpException', error.message),
    );
  }
  return classifyCommonDownloadTransportFailure(error, phase: phase);
}
