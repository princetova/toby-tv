import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:toby_tv/features/auth/data/auth_api_client.dart';
import 'package:toby_tv/features/auth/data/auth_repository.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';

void main() {
  test(
    'profile synchronization uses a Firebase bearer token and no password',
    () async {
      final client = MockClient((request) async {
        expect(request.url.path, '/api/v1/auth/profile');
        expect(request.headers['authorization'], 'Bearer firebase-id-token');
        expect(request.body, isNot(contains('password')));
        return http.Response(
          '{"id":"profile-1","displayName":"Viewer","email":"viewer@example.com"}',
          201,
          headers: {'content-type': 'application/json'},
        );
      });
      final repository = AuthRepository(
        AuthApiClient(
          client: client,
          baseUri: Uri.parse('https://example.test/api/v1/'),
        ),
      );

      final user = await repository.syncProfile(
        idToken: 'firebase-id-token',
        displayName: 'Viewer',
        marketingOptIn: true,
      );
      expect(user.id, 'profile-1');
    },
  );

  test('API errors preserve safe server code and message', () async {
    final client = MockClient(
      (_) async => http.Response(
        '{"error":{"code":"UNAUTHORIZED","message":"Authentication is required.","details":[]}}',
        401,
        headers: {'content-type': 'application/json'},
      ),
    );
    final repository = AuthRepository(
      AuthApiClient(
        client: client,
        baseUri: Uri.parse('https://example.test/api/v1/'),
      ),
    );

    await expectLater(
      repository.getCurrentUser('invalid-token'),
      throwsA(
        isA<AuthApiException>().having(
          (error) => error.code,
          'code',
          'UNAUTHORIZED',
        ),
      ),
    );
  });
}
