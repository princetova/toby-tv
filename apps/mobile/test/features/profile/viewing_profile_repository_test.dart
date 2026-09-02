import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:toby_tv/features/auth/data/auth_api_client.dart';
import 'package:toby_tv/features/auth/data/firebase_auth_gateway.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';
import 'package:toby_tv/features/profile/data/viewing_profile_repository.dart';

void main() {
  test('profile GET uses the current token without forcing refresh', () async {
    final fixture = _Fixture((request, requestNumber) async {
      expect(request.method, 'GET');
      expect(request.url.path, '/api/v1/profile');
      expect(request.headers['authorization'], 'Bearer cached-token');
      return _profileResponse(name: 'Current Viewer');
    });

    final profile = await fixture.repository.get();

    expect(profile.name, 'Current Viewer');
    expect(fixture.requests, 1);
    expect(fixture.firebase.forceRefreshValues, [false]);
  });

  test('profile GET force-refreshes once after a 401', () async {
    final fixture = _Fixture((request, requestNumber) async {
      if (requestNumber == 1) {
        expect(request.headers['authorization'], 'Bearer cached-token');
        return _unauthorizedResponse();
      }
      expect(request.headers['authorization'], 'Bearer fresh-token');
      return _profileResponse(name: 'Refreshed Viewer');
    });

    final profile = await fixture.repository.get();

    expect(profile.name, 'Refreshed Viewer');
    expect(fixture.requests, 2);
    expect(fixture.firebase.forceRefreshValues, [false, true]);
  });

  test('profile GET surfaces a second 401 without looping', () async {
    final fixture = _Fixture(
      (request, requestNumber) async => _unauthorizedResponse(),
    );

    await expectLater(
      fixture.repository.get(),
      throwsA(
        isA<AuthApiException>()
            .having((error) => error.statusCode, 'statusCode', 401)
            .having((error) => error.code, 'code', 'UNAUTHORIZED'),
      ),
    );

    expect(fixture.requests, 2);
    expect(fixture.firebase.forceRefreshValues, [false, true]);
  });

  test('successful profile create performs one mutation request', () async {
    final fixture = _Fixture((request, requestNumber) async {
      expect(request.method, 'POST');
      expect(request.headers['authorization'], 'Bearer cached-token');
      expect(jsonDecode(request.body), {'name': 'New Viewer'});
      return _profileResponse(name: 'New Viewer', statusCode: 201);
    });

    final profile = await fixture.repository.create(name: 'New Viewer');

    expect(profile.name, 'New Viewer');
    expect(fixture.requests, 1);
    expect(fixture.firebase.forceRefreshValues, [false]);
  });

  test('profile create retries only the guard-rejected 401 once', () async {
    final fixture = _Fixture((request, requestNumber) async {
      if (requestNumber == 1) return _unauthorizedResponse();
      expect(request.method, 'POST');
      expect(request.headers['authorization'], 'Bearer fresh-token');
      return _profileResponse(name: 'New Viewer', statusCode: 201);
    });

    final profile = await fixture.repository.create(name: 'New Viewer');

    expect(profile.name, 'New Viewer');
    expect(fixture.requests, 2);
    expect(fixture.firebase.forceRefreshValues, [false, true]);
  });

  test('successful profile update performs one mutation request', () async {
    final fixture = _Fixture((request, requestNumber) async {
      expect(request.method, 'PATCH');
      expect(request.headers['authorization'], 'Bearer cached-token');
      expect(jsonDecode(request.body), {'name': 'Updated Viewer', 'bio': null});
      return _profileResponse(name: 'Updated Viewer');
    });

    final profile = await fixture.repository.update(name: 'Updated Viewer');

    expect(profile.name, 'Updated Viewer');
    expect(fixture.requests, 1);
    expect(fixture.firebase.forceRefreshValues, [false]);
  });

  test('profile update retries only the guard-rejected 401 once', () async {
    final fixture = _Fixture((request, requestNumber) async {
      if (requestNumber == 1) return _unauthorizedResponse();
      expect(request.method, 'PATCH');
      expect(request.headers['authorization'], 'Bearer fresh-token');
      return _profileResponse(name: 'Updated Viewer');
    });

    final profile = await fixture.repository.update(name: 'Updated Viewer');

    expect(profile.name, 'Updated Viewer');
    expect(fixture.requests, 2);
    expect(fixture.firebase.forceRefreshValues, [false, true]);
  });

  test('profile update sends the bounded public bio', () async {
    final fixture = _Fixture((request, requestNumber) async {
      expect(jsonDecode(request.body), {
        'name': 'Updated Viewer',
        'bio': 'Film night regular.',
      });
      return _profileResponse(name: 'Updated Viewer');
    });

    await fixture.repository.update(
      name: 'Updated Viewer',
      bio: 'Film night regular.',
    );

    expect(fixture.requests, 1);
  });
}

http.Response _unauthorizedResponse() => http.Response(
  '{"error":{"code":"UNAUTHORIZED","message":"Authentication is required."}}',
  401,
);

http.Response _profileResponse({required String name, int statusCode = 200}) =>
    http.Response(
      jsonEncode({'id': 'profile-1', 'name': name, 'avatarKey': null}),
      statusCode,
    );

class _Fixture {
  _Fixture(Future<http.Response> Function(http.Request, int) handler)
    : firebase = _FakeFirebaseGateway() {
    client = MockClient((request) {
      requests++;
      return handler(request, requests);
    });
    repository = HttpViewingProfileRepository(
      AuthApiClient(
        client: client,
        baseUri: Uri.parse('https://example.test/api/v1/'),
      ),
      firebase,
    );
  }

  final _FakeFirebaseGateway firebase;
  late MockClient client;
  late HttpViewingProfileRepository repository;
  var requests = 0;
}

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
