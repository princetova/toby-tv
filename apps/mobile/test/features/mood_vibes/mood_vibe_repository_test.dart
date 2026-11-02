import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:toby_tv/features/auth/data/auth_api_client.dart';
import 'package:toby_tv/features/auth/data/firebase_auth_gateway.dart';
import 'package:toby_tv/features/mood_vibes/data/mood_vibe_repository.dart';

void main() {
  test('viewer vocabulary uses the current Firebase token', () async {
    final firebase = _FirebaseFixture();
    http.Request? captured;
    final repository = _repository(
      MockClient((request) async {
        captured = request;
        return _jsonResponse([_vibeJson]);
      }),
      firebase,
    );

    final result = await repository.enabledVocabulary();

    expect(result.single.label, 'Rainy Night');
    expect(captured?.method, 'GET');
    expect(captured?.url.path, '/api/v1/mood-vibes');
    expect(captured?.headers['authorization'], 'Bearer current-token');
    expect(firebase.refreshes, [false]);
  });

  test('a genuine 401 refreshes once and retries the same request', () async {
    final firebase = _FirebaseFixture();
    var calls = 0;
    final authorizations = <String?>[];
    final repository = _repository(
      MockClient((request) async {
        calls++;
        authorizations.add(request.headers['authorization']);
        if (calls == 1) {
          return http.Response(
            '{"error":{"code":"UNAUTHORIZED","message":"Unauthorized"}}',
            401,
          );
        }
        return _jsonResponse([_vibeJson]);
      }),
      firebase,
    );

    expect((await repository.enabledVocabulary()).single.id, 'vibe-rain');
    expect(calls, 2);
    expect(authorizations, ['Bearer current-token', 'Bearer fresh-token']);
    expect(firebase.refreshes, [false, true]);
  });

  test('paged title request preserves the bounded cursor contract', () async {
    final firebase = _FirebaseFixture();
    http.Request? captured;
    final repository = _repository(
      MockClient((request) async {
        captured = request;
        return _jsonResponse({
          'vibe': _vibeJson,
          'items': <Object>[],
          'nextCursor': null,
        });
      }),
      firebase,
    );

    final page = await repository.titles('vibe-rain', cursor: 'next');

    expect(page.items, isEmpty);
    expect(captured?.url.path, '/api/v1/mood-vibes/vibe-rain/titles');
    expect(captured?.url.queryParameters, {'limit': '20', 'cursor': 'next'});
    expect(firebase.refreshes, [false]);
  });
}

HttpMoodVibeRepository _repository(
  http.Client client,
  FirebaseAuthGateway firebase,
) => HttpMoodVibeRepository(
  AuthApiClient(
    client: client,
    baseUri: Uri.parse('https://example.test/api/v1/'),
  ),
  firebase,
);

http.Response _jsonResponse(Object body, [int status = 200]) =>
    http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      status,
      headers: const {'content-type': 'application/json; charset=utf-8'},
    );

const _vibeJson = {
  'id': 'vibe-rain',
  'emoji': '🌧️',
  'label': 'Rainy Night',
  'description': 'Moody stories.',
  'displayOrder': 10,
};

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
