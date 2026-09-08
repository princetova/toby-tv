import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:toby_tv/features/admin/data/admin_artwork_upload.dart';
import 'package:toby_tv/features/auth/data/auth_api_client.dart';
import 'package:toby_tv/features/auth/data/firebase_auth_gateway.dart';
import 'package:toby_tv/features/messaging/data/message_image_upload.dart';

class _Firebase implements FirebaseAuthGateway {
  final refreshes = <bool>[];

  @override
  Future<String> getIdToken({bool forceRefresh = false}) async {
    refreshes.add(forceRefresh);
    return forceRefresh ? 'fresh-token' : 'current-token';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Upload implements AdminArtworkUploadClient {
  var calls = 0;
  PickedAdminArtwork? artwork;

  @override
  Future<void> upload({
    required PickedAdminArtwork artwork,
    required Uri uploadUrl,
    required Map<String, String> headers,
    required void Function(double progress) onProgress,
  }) async {
    calls++;
    this.artwork = artwork;
    expect(uploadUrl.host, 'storage.example.test');
    expect(headers, {'content-type': 'image/png'});
    onProgress(0.25);
    onProgress(0.75);
    onProgress(1);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'gallery bytes decode and re-encode as bounded metadata-free PNG',
    () async {
      final source = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
      );
      final result = await normalizePrivateMessageImage(source);
      expect(result.width, 1);
      expect(result.height, 1);
      expect(
        result.bytes.length,
        lessThanOrEqualTo(privateMessageImageMaxBytes),
      );
      expect(result.bytes.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);
    },
  );

  test(
    'direct upload exposes real progress and finalizes only after PUT',
    () async {
      final firebase = _Firebase();
      final transfer = _Upload();
      final paths = <String>[];
      final bodies = <Object?>[];
      final client = MockClient((request) async {
        paths.add(request.url.path);
        bodies.add(request.body.isEmpty ? null : jsonDecode(request.body));
        expect(request.headers['authorization'], 'Bearer current-token');
        if (request.url.path.endsWith('/messages/images/uploads')) {
          return http.Response(
            jsonEncode({
              'uploadId': '11111111-1111-4111-8111-111111111111',
              'uploadUrl': 'https://storage.example.test/pending',
              'requiredHeaders': {'content-type': 'image/png'},
            }),
            201,
          );
        }
        return http.Response(
          jsonEncode({
            'uploadId': '11111111-1111-4111-8111-111111111111',
            'width': 1200,
            'height': 900,
            'mimeType': 'image/png',
          }),
          201,
        );
      });
      final repository = HttpMessageImageUploadRepository(
        AuthApiClient(
          client: client,
          baseUri: Uri.parse('https://example.test/api/v1/'),
        ),
        firebase,
        transfer,
      );
      final progress = <double>[];
      final approved = await repository.upload(
        recipientPublicProfileId: 'public-b',
        image: PreparedPrivateMessageImage(
          bytes: Uint8List(32),
          width: 1200,
          height: 900,
        ),
        onProgress: progress.add,
        isCancelled: () => false,
      );
      expect(approved.uploadId, '11111111-1111-4111-8111-111111111111');
      expect(paths, [
        '/api/v1/messages/images/uploads',
        '/api/v1/messages/images/uploads/11111111-1111-4111-8111-111111111111/complete',
      ]);
      expect(bodies.first, {
        'recipientPublicProfileId': 'public-b',
        'mimeType': 'image/png',
        'fileSizeBytes': 32,
      });
      expect(jsonEncode(bodies), isNot(contains('bytes')));
      expect(transfer.calls, 1);
      expect(transfer.artwork?.mimeType, 'image/png');
      expect(progress, [0.25, 0.75, 1]);
      expect(firebase.refreshes, [false, false]);
    },
  );

  test(
    'cancel after authorization invalidates the session and never completes',
    () async {
      final paths = <String>[];
      final client = MockClient((request) async {
        paths.add(request.url.path);
        if (request.method == 'DELETE') {
          return http.Response('{"cancelled":true}', 200);
        }
        return http.Response(
          jsonEncode({
            'uploadId': '11111111-1111-4111-8111-111111111111',
            'uploadUrl': 'https://storage.example.test/pending',
            'requiredHeaders': {'content-type': 'image/png'},
          }),
          201,
        );
      });
      final repository = HttpMessageImageUploadRepository(
        AuthApiClient(
          client: client,
          baseUri: Uri.parse('https://example.test/api/v1/'),
        ),
        _Firebase(),
        _Upload(),
      );
      await expectLater(
        repository.upload(
          recipientPublicProfileId: 'public-b',
          image: PreparedPrivateMessageImage(
            bytes: Uint8List(32),
            width: 10,
            height: 10,
          ),
          onProgress: (_) {},
          isCancelled: () => true,
        ),
        throwsA(isA<MessageImageUploadCancelled>()),
      );
      expect(paths.where((path) => path.endsWith('/complete')), isEmpty);
      expect(
        paths.where((path) => path.contains('/uploads/1111')),
        hasLength(1),
      );
    },
  );
}
