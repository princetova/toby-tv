import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:toby_tv/features/auth/data/auth_api_client.dart';
import 'package:toby_tv/features/auth/data/auth_repository.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';

void main() {
  test('registration maps the reviewed verification response', () async {
    final client = MockClient((request) async {
      expect(request.url.path, '/api/v1/auth/register');
      return http.Response(
        '{"status":"verification_required","email":"viewer@example.com",'
        '"delivery":{"channel":"email","destination":"vi••••@example.com"},'
        '"expiresInSeconds":900}',
        202,
        headers: {'content-type': 'application/json'},
      );
    });
    final repository = AuthRepository(
      AuthApiClient(
        client: client,
        baseUri: Uri.parse('https://example.test/api/v1/'),
      ),
    );

    final delivery = await repository.register(
      displayName: 'Viewer',
      email: 'viewer@example.com',
      password: 'a long memorable passphrase',
      marketingOptIn: false,
    );

    expect(delivery.email, 'viewer@example.com');
    expect(delivery.maskedDestination, 'vi••••@example.com');
    expect(delivery.expiresInSeconds, 900);
  });

  test('API errors preserve safe server code and message', () async {
    final client = MockClient(
      (_) async => http.Response(
        '{"error":{"code":"INVALID_CREDENTIALS",'
        '"message":"The email or password is incorrect.","details":[]}}',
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
      repository.login(email: 'viewer@example.com', password: 'wrong'),
      throwsA(
        isA<AuthApiException>()
            .having((error) => error.code, 'code', 'INVALID_CREDENTIALS')
            .having(
              (error) => error.message,
              'message',
              'The email or password is incorrect.',
            ),
      ),
    );
  });
}
