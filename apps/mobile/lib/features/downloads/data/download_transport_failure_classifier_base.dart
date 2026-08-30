import 'dart:async';

import 'package:http/http.dart' as http;

import '../domain/download_diagnostics.dart';
import 'download_transport_failure.dart';

DownloadTransportFailure classifyCommonDownloadTransportFailure(
  Object error, {
  required DownloadTransferPhase phase,
}) {
  if (error is TimeoutException) {
    return DownloadTransportFailure(
      code: phase == DownloadTransferPhase.connecting
          ? DownloadFailureCode.transferConnectTimeout
          : DownloadFailureCode.transferStreamAborted,
      detail: safeDownloadDiagnosticDetail('TimeoutException', error.message),
    );
  }
  if (error is http.ClientException) {
    final message = error.message;
    return DownloadTransportFailure(
      code: _clientFailureCode(message, phase),
      detail: safeDownloadDiagnosticDetail('ClientException', message),
    );
  }
  return const DownloadTransportFailure(
    code: DownloadFailureCode.transferConnectionFailed,
  );
}

DownloadFailureCode classifyMessageBasedTransportFailure(
  String message, {
  required DownloadFailureCode fallback,
}) {
  final normalized = message.toLowerCase();
  if (normalized.contains('failed host lookup') ||
      normalized.contains('host lookup failed') ||
      normalized.contains('name or service not known') ||
      normalized.contains('nodename nor servname')) {
    return DownloadFailureCode.transferDnsFailed;
  }
  if (normalized.contains('handshake') ||
      normalized.contains('certificate_verify_failed') ||
      normalized.contains('certificate verify failed')) {
    return DownloadFailureCode.transferTlsFailed;
  }
  if (normalized.contains('timed out') || normalized.contains('timeout')) {
    return DownloadFailureCode.transferConnectTimeout;
  }
  if (normalized.contains('connection reset') ||
      normalized.contains('forcibly closed by the remote host')) {
    return DownloadFailureCode.transferConnectionReset;
  }
  if (normalized.contains('connection closed') ||
      normalized.contains('connection terminated') ||
      normalized.contains('broken pipe')) {
    return DownloadFailureCode.transferConnectionClosed;
  }
  return fallback;
}

String? safeDownloadDiagnosticDetail(String type, String? message) {
  if (message == null || message.trim().isEmpty) return type;
  var safe = message.replaceAll(RegExp(r'[\r\n\t]+'), ' ').trim();
  safe = safe.replaceAll(
    RegExp(r'https?://[^\s]+', caseSensitive: false),
    '[redacted-url]',
  );
  safe = safe.replaceAll(
    RegExp(
      r'\b(?:token|jwt|authorization|signature|credential|password|secret)\s*[=:]\s*[^\s,;]+',
      caseSensitive: false,
    ),
    '[redacted]',
  );
  safe = safe.replaceAll(
    RegExp(r'\bBearer\s+[^\s,;]+', caseSensitive: false),
    'Bearer [redacted]',
  );
  safe = safe.replaceAll(
    RegExp(r'\b[A-Za-z0-9_-]{12,}\.[A-Za-z0-9_-]{12,}\.[A-Za-z0-9_-]{12,}\b'),
    '[redacted-jwt]',
  );
  if (safe.length > 160) safe = '${safe.substring(0, 157)}...';
  return '$type: $safe';
}

DownloadFailureCode _clientFailureCode(
  String message,
  DownloadTransferPhase phase,
) => classifyMessageBasedTransportFailure(
  message,
  fallback: phase == DownloadTransferPhase.streaming
      ? DownloadFailureCode.transferStreamAborted
      : DownloadFailureCode.transferHttpClientFailed,
);
