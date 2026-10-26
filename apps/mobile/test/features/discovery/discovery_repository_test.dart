import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:toby_tv/features/auth/data/auth_api_client.dart';
import 'package:toby_tv/features/auth/data/firebase_auth_gateway.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';
import 'package:toby_tv/features/discovery/data/discovery_repository.dart';

void main() {
  test('malformed Home data is not classified as offline', () {
    expect(
      classifyDiscoveryFailure(const FormatException('bad discovery payload')),
      DiscoveryFailureKind.malformed,
    );
    expect(
      classifyDiscoveryFailure(
        const AuthApiException(
          code: 'HTTP_500',
          message: 'Service unavailable.',
          statusCode: 500,
        ),
      ),
      DiscoveryFailureKind.server,
    );
  });

  test(
    'Home uses the current Firebase token without forcing refresh',
    () async {
      final firebase = _FakeFirebaseGateway();
      var requests = 0;
      final repository = HttpDiscoveryRepository(
        AuthApiClient(
          client: MockClient((request) async {
            requests++;
            expect(request.url.path, '/api/v1/discovery/home');
            expect(request.headers['authorization'], 'Bearer cached-token');
            return http.Response(jsonEncode(_homeJson), 200);
          }),
          baseUri: Uri.parse('https://example.test/api/v1/'),
        ),
        firebase,
      );

      final home = await repository.home();

      expect(home.featured, isNull);
      expect(home.continueWatching, isEmpty);
      expect(home.rails.single.title, 'Trending Now');
      expect(requests, 1);
      expect(firebase.forceRefreshValues, [false]);
    },
  );

  test('Home force-refreshes once after a 401 and retries normally', () async {
    final firebase = _FakeFirebaseGateway();
    var requests = 0;
    final repository = HttpDiscoveryRepository(
      AuthApiClient(
        client: MockClient((request) async {
          requests++;
          if (requests == 1) {
            expect(request.headers['authorization'], 'Bearer cached-token');
            return _unauthorizedResponse;
          }
          expect(request.headers['authorization'], 'Bearer fresh-token');
          return http.Response(jsonEncode(_homeJson), 200);
        }),
        baseUri: Uri.parse('https://example.test/api/v1/'),
      ),
      firebase,
    );

    final home = await repository.home();

    expect(home.rails.single.key, 'trending');
    expect(requests, 2);
    expect(firebase.forceRefreshValues, [false, true]);
  });

  test('Home surfaces a repeated 401 without another retry loop', () async {
    final firebase = _FakeFirebaseGateway();
    var requests = 0;
    final repository = HttpDiscoveryRepository(
      AuthApiClient(
        client: MockClient((request) async {
          requests++;
          return _unauthorizedResponse;
        }),
        baseUri: Uri.parse('https://example.test/api/v1/'),
      ),
      firebase,
    );

    await expectLater(
      repository.home(),
      throwsA(
        isA<AuthApiException>()
            .having((error) => error.statusCode, 'statusCode', 401)
            .having((error) => error.code, 'code', 'UNAUTHORIZED'),
      ),
    );

    expect(requests, 2);
    expect(firebase.forceRefreshValues, [false, true]);
  });

  test('Search rejects a malformed catalogue payload safely', () async {
    final repository = HttpDiscoveryRepository(
      AuthApiClient(
        client: MockClient((request) async {
          expect(request.url.path, '/api/v1/catalogue/search');
          return http.Response(
            jsonEncode({'items': 'not-a-list', 'nextCursor': null}),
            200,
          );
        }),
        baseUri: Uri.parse('https://example.test/api/v1/'),
      ),
      _FakeFirebaseGateway(),
    );

    await expectLater(
      repository.search(query: 'story'),
      throwsA(isA<FormatException>()),
    );
  });

  test(
    'Search rejects a malformed title without leaking cast failures',
    () async {
      final repository = HttpDiscoveryRepository(
        AuthApiClient(
          client: MockClient(
            (_) async => http.Response(
              jsonEncode({
                'items': [
                  {'id': 42},
                ],
                'nextCursor': null,
              }),
              200,
            ),
          ),
          baseUri: Uri.parse('https://example.test/api/v1/'),
        ),
        _FakeFirebaseGateway(),
      );

      await expectLater(
        repository.search(query: 'story'),
        throwsA(isA<FormatException>()),
      );
    },
  );

  test('Add to My List returns the server-confirmed canonical item', () async {
    final firebase = _FakeFirebaseGateway();
    var requests = 0;
    final repository = HttpDiscoveryRepository(
      AuthApiClient(
        client: MockClient((request) async {
          requests++;
          expect(request.method, 'POST');
          expect(request.url.path, '/api/v1/my-list/title-1');
          return http.Response(jsonEncode(_myListItemJson), 201);
        }),
        baseUri: Uri.parse('https://example.test/api/v1/'),
      ),
      firebase,
    );

    final item = await repository.addToMyList('title-1');

    expect(item.id, 'saved-1');
    expect(item.title.id, 'title-1');
    expect(item.title.title, 'Big Buck Bunny');
    expect(requests, 1);
  });
}

final _unauthorizedResponse = http.Response(
  '{"error":{"code":"UNAUTHORIZED","message":"Authentication is required."}}',
  401,
);

const _homeJson = {
  'featured': null,
  'continueWatching': <Object>[],
  'rails': <Object>[
    {'key': 'trending', 'title': 'Trending Now', 'items': <Object>[]},
  ],
};

const _myListItemJson = {
  'id': 'saved-1',
  'addedAt': '2026-09-01T10:00:00.000Z',
  'title': {
    'id': 'title-1',
    'kind': 'MOVIE',
    'title': 'Big Buck Bunny',
    'slug': 'big-buck-bunny',
    'synopsis': 'An open animated short.',
    'releaseYear': 2008,
    'maturityRating': 'G',
    'runtimeMinutes': 10,
    'playbackAvailable': true,
    'genres': <Object>[],
  },
};

class _FakeFirebaseGateway implements FirebaseAuthGateway {
  final forceRefreshValues = <bool>[];

  @override
  Future<String> getIdToken({bool forceRefresh = false}) async {
    forceRefreshValues.add(forceRefresh);
    return forceRefresh ? 'fresh-token' : 'cached-token';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
