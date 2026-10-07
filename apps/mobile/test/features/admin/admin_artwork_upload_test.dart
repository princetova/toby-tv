import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:toby_tv/features/admin/data/admin_artwork_upload.dart';

void main() {
  test('uploads bytes with only the required CORS header', () async {
    late http.Request captured;
    final client = MockClient((request) async {
      captured = request;
      return http.Response('', 200);
    });
    final progress = <double>[];
    final uploader = HttpAdminArtworkUploadClient(client: client);

    await uploader.upload(
      artwork: PickedAdminArtwork(
        name: 'poster.png',
        bytes: Uint8List.fromList(List<int>.filled(150000, 1)),
        mimeType: 'image/png',
      ),
      uploadUrl: Uri.parse('https://storage.example.test/temporary'),
      headers: const {'content-type': 'image/png'},
      onProgress: progress.add,
    );

    expect(captured.headers['content-type'], 'image/png');
    expect(captured, isA<http.Request>());
    expect(captured.headers.keys, containsAll(<String>['content-type']));
    expect(captured.headers, isNot(contains('cache-control')));
    expect(captured.headers, isNot(contains('authorization')));
    expect(captured.bodyBytes.length, 150000);
    expect(progress.last, 1);
  });

  test('does not report completion before remote acknowledgement', () async {
    final acknowledgement = Completer<int>();
    final client = _AcknowledgingClient(acknowledgement.future);
    final progress = <double>[];
    final uploader = HttpAdminArtworkUploadClient(client: client);

    final upload = uploader.upload(
      artwork: PickedAdminArtwork(
        name: 'poster.png',
        bytes: Uint8List.fromList(List<int>.filled(150000, 1)),
        mimeType: 'image/png',
      ),
      uploadUrl: Uri.parse('https://storage.example.test/temporary'),
      headers: const {'content-type': 'image/png'},
      onProgress: progress.add,
    );

    await client.bodyReceived.future;
    expect(progress, isNotEmpty);
    expect(progress.last, lessThan(1));

    acknowledgement.complete(200);
    await upload;
    expect(progress.last, 1);
  });

  test('CORS-style network failure remains incomplete and retryable', () async {
    final acknowledgement = Completer<int>();
    final client = _AcknowledgingClient(acknowledgement.future);
    final progress = <double>[];
    final uploader = HttpAdminArtworkUploadClient(client: client);

    final expectation = expectLater(
      uploader.upload(
        artwork: PickedAdminArtwork(
          name: 'poster.png',
          bytes: Uint8List.fromList(List<int>.filled(150000, 1)),
          mimeType: 'image/png',
        ),
        uploadUrl: Uri.parse('https://storage.example.test/temporary'),
        headers: const {'content-type': 'image/png'},
        onProgress: progress.add,
      ),
      throwsA(isA<AdminArtworkUploadFailure>()),
    );
    await client.bodyReceived.future;
    acknowledgement.completeError(http.ClientException('Failed to fetch'));
    await expectation;

    expect(progress, isNotEmpty);
    expect(progress, isNot(contains(1)));
  });

  test('reports a safe diagnostic code for an R2 HTTP rejection', () async {
    final uploader = HttpAdminArtworkUploadClient(
      client: MockClient((_) async => http.Response('', 403)),
    );

    await expectLater(
      uploader.upload(
        artwork: PickedAdminArtwork(
          name: 'poster.png',
          bytes: Uint8List.fromList([1]),
          mimeType: 'image/png',
        ),
        uploadUrl: Uri.parse('https://storage.example.test/temporary'),
        headers: const {'content-type': 'image/png'},
        onProgress: (_) {},
      ),
      throwsA(
        isA<AdminArtworkUploadFailure>()
            .having(
              (error) => error.diagnosticCode,
              'diagnosticCode',
              'storage-http-403',
            )
            .having((error) => error.statusCode, 'statusCode', 403),
      ),
    );
  });
}

class _AcknowledgingClient extends http.BaseClient {
  _AcknowledgingClient(this._status);

  final Future<int> _status;
  final bodyReceived = Completer<void>();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    await request.finalize().drain<void>();
    if (!bodyReceived.isCompleted) bodyReceived.complete();
    final status = await _status;
    return http.StreamedResponse(const Stream<List<int>>.empty(), status);
  }
}
