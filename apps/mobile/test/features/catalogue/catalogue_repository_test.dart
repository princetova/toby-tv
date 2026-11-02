import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:toby_tv/features/auth/data/auth_api_client.dart';
import 'package:toby_tv/features/auth/data/firebase_auth_gateway.dart';
import 'package:toby_tv/features/catalogue/data/catalogue_repository.dart';

void main() {
  test(
    'movie details uses the current Firebase token without forcing refresh',
    () async {
      final firebase = _FakeFirebaseGateway();
      var requests = 0;
      final repository = HttpCatalogueRepository(
        AuthApiClient(
          client: MockClient((request) async {
            requests++;
            expect(request.url.path, '/api/v1/catalogue/movies/fast-details');
            expect(request.headers['authorization'], 'Bearer cached-token');
            return http.Response(jsonEncode(_movieJson), 200);
          }),
          baseUri: Uri.parse('https://example.test/api/v1/'),
        ),
        firebase,
      );

      final movie = await repository.movie('fast-details');

      expect(movie.title, 'Fast Details');
      expect(requests, 1);
      expect(firebase.forceRefreshValues, [false]);
    },
  );

  test('movie details refreshes the token once after a 401 response', () async {
    final firebase = _FakeFirebaseGateway();
    var requests = 0;
    final repository = HttpCatalogueRepository(
      AuthApiClient(
        client: MockClient((request) async {
          requests++;
          if (requests == 1) {
            expect(request.headers['authorization'], 'Bearer cached-token');
            return http.Response(
              '{"error":{"code":"UNAUTHORIZED","message":"Unauthorized"}}',
              401,
            );
          }
          expect(request.headers['authorization'], 'Bearer fresh-token');
          return http.Response(jsonEncode(_movieJson), 200);
        }),
        baseUri: Uri.parse('https://example.test/api/v1/'),
      ),
      firebase,
    );

    final movie = await repository.movie('fast-details');

    expect(movie.title, 'Fast Details');
    expect(requests, 2);
    expect(firebase.forceRefreshValues, [false, true]);
  });
}

const _movieJson = {
  'id': 'movie-fast-details',
  'kind': 'MOVIE',
  'title': 'Fast Details',
  'slug': 'fast-details',
  'synopsis': 'Authoritative details.',
  'releaseYear': 2026,
  'maturityRating': 'PG',
  'runtimeMinutes': 90,
  'genres': <Object>[],
  'playbackAvailable': true,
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
