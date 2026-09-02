import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:toby_tv/features/auth/data/auth_api_client.dart';
import 'package:toby_tv/features/auth/data/firebase_auth_gateway.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';
import 'package:toby_tv/features/profile/data/public_profile_repository.dart';

void main() {
  test('fetches one safe public profile with the current token', () async {
    final fixture = _Fixture((request, requestNumber) async {
      expect(request.method, 'GET');
      expect(request.url.path, '/api/v1/profile/public/public-a');
      expect(request.headers['authorization'], 'Bearer current-token');
      return _profileResponse();
    });

    final profile = await fixture.repository.get('public-a');

    expect(profile.publicProfileId, 'public-a');
    expect(profile.displayName, 'Amina');
    expect(profile.bio, 'Film night regular.');
    expect(fixture.requests, 1);
    expect(fixture.firebase.forceRefreshValues, [false]);
  });

  test('401 refreshes once while non-auth errors do not refresh', () async {
    final unauthorized = _Fixture((request, requestNumber) async {
      if (requestNumber == 1) {
        return http.Response(
          '{"error":{"code":"UNAUTHORIZED","message":"Authentication is required."}}',
          401,
        );
      }
      expect(request.headers['authorization'], 'Bearer fresh-token');
      return _profileResponse();
    });

    await unauthorized.repository.get('public-a');
    expect(unauthorized.requests, 2);
    expect(unauthorized.firebase.forceRefreshValues, [false, true]);

    final notFound = _Fixture(
      (_, _) async => http.Response(
        '{"error":{"code":"PUBLIC_PROFILE_NOT_AVAILABLE","message":"This profile is unavailable."}}',
        404,
      ),
    );
    await expectLater(
      notFound.repository.get('missing'),
      throwsA(
        isA<AuthApiException>().having(
          (error) => error.statusCode,
          'statusCode',
          404,
        ),
      ),
    );
    expect(notFound.firebase.forceRefreshValues, [false]);
  });
}

http.Response _profileResponse() => http.Response(
  jsonEncode({
    'publicProfileId': 'public-a',
    'displayName': 'Amina',
    'avatarRef': null,
    'bio': 'Film night regular.',
    'isViewer': false,
  }),
  200,
);

class _Fixture {
  _Fixture(Future<http.Response> Function(http.Request, int) handler)
    : firebase = _FakeFirebaseGateway() {
    client = MockClient((request) {
      requests++;
      return handler(request, requests);
    });
    repository = HttpPublicProfileRepository(
      AuthApiClient(
        client: client,
        baseUri: Uri.parse('https://example.test/api/v1/'),
      ),
      firebase,
    );
  }

  final _FakeFirebaseGateway firebase;
  late MockClient client;
  late HttpPublicProfileRepository repository;
  var requests = 0;
}

class _FakeFirebaseGateway implements FirebaseAuthGateway {
  final forceRefreshValues = <bool>[];

  @override
  Future<String> getIdToken({bool forceRefresh = false}) async {
    forceRefreshValues.add(forceRefresh);
    return forceRefresh ? 'fresh-token' : 'current-token';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
