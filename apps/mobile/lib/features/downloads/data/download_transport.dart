import 'dart:async';

import 'package:http/http.dart' as http;

import 'local_download_store.dart';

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

class DownloadTransferException implements Exception {
  const DownloadTransferException(this.message);
  final String message;
}

class DownloadCancelledException implements Exception {
  const DownloadCancelledException();
}

typedef DownloadProgress = void Function(int bytesReceived, int? totalBytes);

abstract interface class DownloadTransport {
  Future<DownloadTransferResult> transfer({
    required Uri uri,
    required LocalDownloadByteSink sink,
    required DownloadCancellation cancellation,
    required DownloadProgress onProgress,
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
  }) async {
    _validateUri(uri);
    cancellation.throwIfCancelled();
    final client = _clientFactory();
    unawaited(cancellation.whenCancelled.then((_) => client.close()));
    try {
      final request = http.Request('GET', uri);
      final response = await client.send(request);
      cancellation.throwIfCancelled();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw const DownloadTransferException(
          'The offline file could not be downloaded. Try again.',
        );
      }
      final totalBytes = response.contentLength;
      var received = 0;
      await for (final chunk in response.stream) {
        cancellation.throwIfCancelled();
        await sink.add(chunk);
        received += chunk.length;
        onProgress(received, totalBytes);
      }
      cancellation.throwIfCancelled();
      if (totalBytes != null && received != totalBytes) {
        throw const DownloadTransferException(
          'The offline file was incomplete. Try again.',
        );
      }
      return DownloadTransferResult(
        bytesReceived: received,
        totalBytes: totalBytes,
      );
    } on DownloadCancelledException {
      rethrow;
    } on DownloadTransferException {
      rethrow;
    } catch (_) {
      if (cancellation.isCancelled) throw const DownloadCancelledException();
      throw const DownloadTransferException(
        'The offline file could not be downloaded. Try again.',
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
      );
    }
  }
}
