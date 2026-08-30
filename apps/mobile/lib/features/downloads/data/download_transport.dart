import 'dart:async';

import 'package:http/http.dart' as http;

import 'local_download_store.dart';
import '../domain/download_diagnostics.dart';
import 'download_transport_failure.dart';
import 'download_transport_failure_classifier.dart';

class DownloadCancellation {
  final Completer<void> _cancelled = Completer<void>();

  bool get isCancelled => _cancelled.isCompleted;
  Future<void> get whenCancelled => _cancelled.future;

  void cancel() {
    if (!_cancelled.isCompleted) _cancelled.complete();
  }

  void throwIfCancelled() {
    if (isCancelled) throw const DownloadCancelledException();
  }
}

class DownloadTransferResult {
  const DownloadTransferResult({required this.bytesReceived, this.totalBytes});

  final int bytesReceived;
  final int? totalBytes;
}

class DownloadTransferException extends DownloadDiagnosticException {
  const DownloadTransferException(
    String message, {
    super.code = DownloadFailureCode.unknownDownloadFailure,
    super.detail,
  }) : super(message: message);
}

class DownloadCancelledException implements Exception {
  const DownloadCancelledException();
}

class DownloadRangeRestartException implements Exception {
  const DownloadRangeRestartException();
}

typedef DownloadProgress = void Function(int bytesReceived, int? totalBytes);

abstract interface class DownloadTransport {
  Future<DownloadTransferResult> transfer({
    required Uri uri,
    required LocalDownloadByteSink sink,
    required DownloadCancellation cancellation,
    required DownloadProgress onProgress,
    int startOffset = 0,
  });
}

class HttpDownloadTransport implements DownloadTransport {
  HttpDownloadTransport({http.Client Function()? clientFactory})
    : _clientFactory = clientFactory ?? http.Client.new;

  final http.Client Function() _clientFactory;

  @override
  Future<DownloadTransferResult> transfer({
    required Uri uri,
    required LocalDownloadByteSink sink,
    required DownloadCancellation cancellation,
    required DownloadProgress onProgress,
    int startOffset = 0,
  }) async {
    _validateUri(uri);
    if (startOffset < 0) throw ArgumentError.value(startOffset, 'startOffset');
    cancellation.throwIfCancelled();
    final client = _clientFactory();
    unawaited(cancellation.whenCancelled.then((_) => client.close()));
    var phase = DownloadTransferPhase.connecting;
    try {
      final request = http.Request('GET', uri);
      if (startOffset > 0) request.headers['range'] = 'bytes=$startOffset-';
      final response = await client.send(request);
      cancellation.throwIfCancelled();
      if (startOffset > 0 &&
          (response.statusCode == 200 || response.statusCode == 416)) {
        throw const DownloadRangeRestartException();
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw DownloadTransferException(
          'The offline file could not be downloaded. Try again.',
          code: _httpFailureCode(response.statusCode),
        );
      }
      final range = response.statusCode == 206
          ? _parseContentRange(response.headers['content-range'])
          : null;
      if (response.statusCode == 206 &&
          (range == null || range.start != startOffset)) {
        throw const DownloadRangeRestartException();
      }
      phase = DownloadTransferPhase.streaming;
      final responseLength = response.contentLength;
      final expectedResponseBytes = range == null
          ? responseLength
          : range.end - range.start + 1;
      if (range != null &&
          responseLength != null &&
          responseLength != expectedResponseBytes) {
        throw const DownloadRangeRestartException();
      }
      final totalBytes =
          range?.total ??
          (responseLength == null ? null : startOffset + responseLength);
      var responseBytes = 0;
      var received = startOffset;
      await for (final chunk in response.stream) {
        cancellation.throwIfCancelled();
        try {
          await sink.add(chunk);
        } catch (_) {
          throw const DownloadTransferException(
            'The offline file could not be saved. Try again.',
            code: DownloadFailureCode.localFileWriteFailed,
          );
        }
        responseBytes += chunk.length;
        received += chunk.length;
        onProgress(received, totalBytes);
      }
      cancellation.throwIfCancelled();
      if (expectedResponseBytes != null &&
          responseBytes != expectedResponseBytes) {
        throw const DownloadTransferException(
          'The offline file was incomplete. Try again.',
          code: DownloadFailureCode.transferLengthMismatch,
        );
      }
      return DownloadTransferResult(
        bytesReceived: received,
        totalBytes: totalBytes,
      );
    } on DownloadCancelledException {
      rethrow;
    } on DownloadRangeRestartException {
      rethrow;
    } on DownloadTransferException {
      rethrow;
    } catch (error) {
      if (cancellation.isCancelled) throw const DownloadCancelledException();
      final failure = classifyDownloadTransportFailure(error, phase: phase);
      throw DownloadTransferException(
        'The offline file could not be downloaded. Try again.',
        code: failure.code,
        detail: failure.detail,
      );
    } finally {
      client.close();
    }
  }

  void _validateUri(Uri uri) {
    if (uri.scheme != 'https' ||
        uri.host != 'stream.mux.com' ||
        uri.queryParameters['token']?.isNotEmpty != true) {
      throw const DownloadTransferException(
        'The download authorization was invalid. Try again.',
        code: DownloadFailureCode.signedUrlInvalid,
      );
    }
  }

  DownloadFailureCode _httpFailureCode(int statusCode) {
    return switch (statusCode) {
      401 => DownloadFailureCode.transferHttp401,
      403 => DownloadFailureCode.transferHttp403,
      404 => DownloadFailureCode.transferHttp404,
      >= 500 => DownloadFailureCode.transferHttp5xx,
      _ => DownloadFailureCode.transferHttpError,
    };
  }

  _ContentRange? _parseContentRange(String? value) {
    if (value == null) return null;
    final match = RegExp(r'^bytes (\d+)-(\d+)/(\d+|\*)$').firstMatch(value);
    if (match == null) return null;
    final start = int.tryParse(match.group(1)!);
    final end = int.tryParse(match.group(2)!);
    final totalValue = match.group(3)!;
    final total = totalValue == '*' ? null : int.tryParse(totalValue);
    if (start == null ||
        end == null ||
        start > end ||
        (total != null && (total <= end || total <= 0))) {
      return null;
    }
    return _ContentRange(start: start, end: end, total: total);
  }
}

class _ContentRange {
  const _ContentRange({
    required this.start,
    required this.end,
    required this.total,
  });

  final int start;
  final int end;
  final int? total;
}
