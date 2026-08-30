import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:toby_tv/features/admin/data/admin_media_upload.dart';

void main() {
  group('chunked admin media upload', () {
    test(
      'uploads sequential Mux ranges and reports completed progress',
      () async {
        final client = _RecordingClient([308, 308, 201]);
        final uploader = HttpAdminDirectUploadClient(
          clientFactory: () => client,
          chunkSizeBytes: 512 * 1024,
          retryBaseDelay: Duration.zero,
        );
        final bytes = Uint8List(1280 * 1024);
        final progress = <double>[];

        await uploader.upload(
          video: PickedAdminVideo(
            name: 'movie.mp4',
            size: bytes.length,
            openRead: () => Stream.value(bytes),
          ),
          uploadUrl: Uri.parse('https://example.test/upload'),
          cancellation: AdminUploadCancellation(),
          onProgress: progress.add,
        );

        expect(client.requests, hasLength(3));
        expect(client.requests.map((request) => request.contentRange), [
          'bytes 0-524287/1310720',
          'bytes 524288-1048575/1310720',
          'bytes 1048576-1310719/1310720',
        ]);
        expect(client.requests.map((request) => request.bodyLength), [
          512 * 1024,
          512 * 1024,
          256 * 1024,
        ]);
        expect(client.requests.map((request) => request.contentLength), [
          512 * 1024,
          512 * 1024,
          256 * 1024,
        ]);
        expect(progress.first, 0);
        expect(progress.last, 1);
        expect(progress, contains(closeTo(0.4, 0.001)));
        expect(progress, contains(closeTo(0.8, 0.001)));
      },
    );

    test('retries only the failed chunk before continuing', () async {
      final client = _RecordingClient([500, 308, 201]);
      final uploader = HttpAdminDirectUploadClient(
        clientFactory: () => client,
        chunkSizeBytes: 256 * 1024,
        maxAttemptsPerChunk: 3,
        retryBaseDelay: Duration.zero,
      );
      final bytes = Uint8List(512 * 1024);

      await uploader.upload(
        video: PickedAdminVideo(
          name: 'movie.mp4',
          size: bytes.length,
          openRead: () => Stream.value(bytes),
        ),
        uploadUrl: Uri.parse('https://example.test/upload'),
        cancellation: AdminUploadCancellation(),
        onProgress: (_) {},
      );

      expect(client.requests, hasLength(3));
      expect(client.requests[0].contentRange, client.requests[1].contentRange);
      expect(client.requests[2].contentRange, 'bytes 262144-524287/524288');
    });

    test('does not start when cancellation was already requested', () async {
      final client = _RecordingClient([201]);
      final uploader = HttpAdminDirectUploadClient(
        clientFactory: () => client,
        chunkSizeBytes: 256 * 1024,
        retryBaseDelay: Duration.zero,
      );
      final cancellation = AdminUploadCancellation()..cancel();

      await expectLater(
        uploader.upload(
          video: PickedAdminVideo(
            name: 'movie.mp4',
            size: 256 * 1024,
            openRead: () => Stream.value(Uint8List(256 * 1024)),
          ),
          uploadUrl: Uri.parse('https://example.test/upload'),
          cancellation: cancellation,
          onProgress: (_) {},
        ),
        throwsA(isA<AdminUploadCancelled>()),
      );
      expect(client.requests, isEmpty);
    });

    test('does not retry a terminal HTTP response', () async {
      final client = _RecordingClient([403]);
      final uploader = HttpAdminDirectUploadClient(
        clientFactory: () => client,
        chunkSizeBytes: 256 * 1024,
        maxAttemptsPerChunk: 5,
        retryBaseDelay: Duration.zero,
      );

      await expectLater(
        uploader.upload(
          video: PickedAdminVideo(
            name: 'movie.mp4',
            size: 256 * 1024,
            openRead: () => Stream.value(Uint8List(256 * 1024)),
          ),
          uploadUrl: Uri.parse('https://example.test/upload'),
          cancellation: AdminUploadCancellation(),
          onProgress: (_) {},
        ),
        throwsA(isA<HttpExceptionForAdminUpload>()),
      );
      expect(client.requests, hasLength(1));
    });

    test('cancellation closes an active request immediately', () async {
      final client = _BlockingClient();
      final uploader = HttpAdminDirectUploadClient(
        clientFactory: () => client,
        chunkSizeBytes: 256 * 1024,
        retryBaseDelay: Duration.zero,
      );
      final cancellation = AdminUploadCancellation();

      final upload = uploader.upload(
        video: PickedAdminVideo(
          name: 'movie.mp4',
          size: 256 * 1024,
          openRead: () => Stream.value(Uint8List(256 * 1024)),
        ),
        uploadUrl: Uri.parse('https://example.test/upload'),
        cancellation: cancellation,
        onProgress: (_) {},
      );
      await client.started.future;
      cancellation.cancel();

      await expectLater(upload, throwsA(isA<AdminUploadCancelled>()));
      expect(client.closed, isTrue);
    });
  });
}

class _RecordedRequest {
  const _RecordedRequest({
    required this.contentRange,
    required this.contentLength,
    required this.bodyLength,
  });

  final String? contentRange;
  final int? contentLength;
  final int bodyLength;
}

class _RecordingClient extends http.BaseClient {
  _RecordingClient(this._statuses);

  final List<int> _statuses;
  final List<_RecordedRequest> requests = [];
  var _index = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final body = await request.finalize().toBytes();
    requests.add(
      _RecordedRequest(
        contentRange: request.headers['content-range'],
        contentLength: request.contentLength,
        bodyLength: body.length,
      ),
    );
    final status = _statuses[_index++];
    return http.StreamedResponse(const Stream<List<int>>.empty(), status);
  }
}

class _BlockingClient extends http.BaseClient {
  final started = Completer<void>();
  final _closedSignal = Completer<void>();
  bool closed = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    await request.finalize().drain<void>();
    started.complete();
    await _closedSignal.future;
    throw http.ClientException('closed for test');
  }

  @override
  void close() {
    closed = true;
    if (!_closedSignal.isCompleted) _closedSignal.complete();
  }
}
