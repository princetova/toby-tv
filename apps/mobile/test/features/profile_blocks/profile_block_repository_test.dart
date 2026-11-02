import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:toby_tv/features/auth/data/auth_api_client.dart';
import 'package:toby_tv/features/auth/data/firebase_auth_gateway.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';
import 'package:toby_tv/features/chat_requests/domain/chat_request_models.dart';
import 'package:toby_tv/features/profile_blocks/data/profile_block_repository.dart';

void main() {
  test('Block sends only the safe public profile route identity', () async {
    final firebase = _FirebaseFixture();
    final client = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/api/v1/profile-blocks/public-b');
      expect(jsonDecode(request.body), isEmpty);
      expect(request.headers['authorization'], 'Bearer current-token');
      return http.Response(
        '{"publicProfileId":"public-b","state":"RESTRICTED"}',
        201,
      );
    });
    final repository = _repository(client, firebase);
    expect(
      (await repository.block('public-b')).kind,
      RelationshipKind.restricted,
    );
    expect(firebase.refreshes, [false]);
  });

  test(
    'list is bounded and Unblock uses DELETE with no ownership payload',
    () async {
      final firebase = _FirebaseFixture();
      final client = MockClient((request) async {
        if (request.method == 'GET') {
          expect(request.url.queryParameters, {
            'limit': '20',
            'cursor': 'opaque+/=',
          });
          return http.Response('{"items":[],"nextCursor":null}', 200);
        }
        expect(request.method, 'DELETE');
        expect(request.url.path, '/api/v1/profile-blocks/public-b');
        expect(request.body, isEmpty);
        return http.Response(
          '{"publicProfileId":"public-b","state":"NONE"}',
          200,
        );
      });
      final repository = _repository(client, firebase);
      await repository.list(cursor: 'opaque+/=');
      expect(
        (await repository.unblock('public-b')).kind,
        RelationshipKind.none,
      );
    },
  );

  for (final status in [401, 403, 404, 429, 500]) {
    test('$status refreshes Firebase only for a genuine 401', () async {
      final firebase = _FirebaseFixture();
      var calls = 0;
      final repository = _repository(
        MockClient((_) async {
          calls++;
          return http.Response(
            '{"error":{"code":"SAFE","message":"Request failed."}}',
            status,
          );
        }),
        firebase,
      );
      await expectLater(
        repository.block('public-b'),
        throwsA(isA<AuthApiException>()),
      );
      expect(calls, status == 401 ? 2 : 1);
      expect(firebase.refreshes, status == 401 ? [false, true] : [false]);
    });
  }
}

HttpProfileBlockRepository _repository(
  http.Client client,
  FirebaseAuthGateway firebase,
) => HttpProfileBlockRepository(
  AuthApiClient(
    client: client,
    baseUri: Uri.parse('https://example.test/api/v1/'),
  ),
  firebase,
);

class _FirebaseFixture implements FirebaseAuthGateway {
  final refreshes = <bool>[];

  @override
  Future<String> getIdToken({bool forceRefresh = false}) async {
    refreshes.add(forceRefresh);
    return forceRefresh ? 'fresh-token' : 'current-token';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
