import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:toby_tv/features/auth/data/auth_api_client.dart';
import 'package:toby_tv/features/auth/data/firebase_auth_gateway.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';
import 'package:toby_tv/features/chat_requests/data/chat_request_repository.dart';
import 'package:toby_tv/features/chat_requests/domain/chat_request_models.dart';

class FirebaseFixture implements FirebaseAuthGateway {
  final refreshes = <bool>[];
  @override
  Future<String> getIdToken({bool forceRefresh = false}) async {
    refreshes.add(forceRefresh);
    return 'fixture-only-token';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test(
    'send supplies only recipient public ID and current token; no ownership/state payload',
    () async {
      final firebase = FirebaseFixture();
      final client = MockClient((request) async {
        expect(jsonDecode(request.body), {
          'recipientPublicProfileId': 'public-b',
        });
        expect(request.url.path, '/api/v1/chat-requests');
        return http.Response(
          '{"publicProfileId":"public-b","state":"OUTGOING_PENDING","requestId":"opaque-request"}',
          201,
        );
      });
      final repository = HttpChatRequestRepository(
        AuthApiClient(
          client: client,
          baseUri: Uri.parse('https://example.test/api/v1/'),
        ),
        firebase,
      );
      expect(
        (await repository.mutate('public-b', ChatRequestAction.send)).kind,
        RelationshipKind.outgoingPending,
      );
      expect(firebase.refreshes, [false]);
    },
  );
  for (final status in [401, 403, 404, 429, 500]) {
    test(
      '$status only authentication rejection gets one forced-refresh retry',
      () async {
        final firebase = FirebaseFixture();
        var calls = 0;
        final client = MockClient((_) async {
          calls++;
          return http.Response(
            '{"error":{"code":"SAFE","message":"Request failed."}}',
            status,
          );
        });
        final repository = HttpChatRequestRepository(
          AuthApiClient(
            client: client,
            baseUri: Uri.parse('https://example.test/api/v1/'),
          ),
          firebase,
        );
        await expectLater(
          repository.mutate(
            'b',
            ChatRequestAction.accept,
            requestId: 'opaque-request',
          ),
          throwsA(isA<AuthApiException>()),
        );
        expect(calls, status == 401 ? 2 : 1);
        expect(firebase.refreshes, status == 401 ? [false, true] : [false]);
      },
    );
  }
  test(
    'bounded incoming encodes cursor; actions identify opaque request only',
    () async {
      final client = MockClient((request) async {
        if (request.method == 'GET') {
          expect(request.url.queryParameters, {
            'limit': '20',
            'cursor': 'opaque+/=',
          });
          return http.Response('{"items":[],"nextCursor":null}', 200);
        }
        expect(jsonDecode(request.body), isEmpty);
        expect(request.url.path, '/api/v1/chat-requests/request-b/cancel');
        return http.Response(
          '{"publicProfileId":"b","state":"NONE","requestId":null}',
          201,
        );
      });
      final repository = HttpChatRequestRepository(
        AuthApiClient(
          client: client,
          baseUri: Uri.parse('https://example.test/api/v1/'),
        ),
        FirebaseFixture(),
      );
      await repository.incoming(cursor: 'opaque+/=');
      await repository.mutate(
        'b',
        ChatRequestAction.cancel,
        requestId: 'request-b',
      );
    },
  );
}
