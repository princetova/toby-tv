import '../domain/auth_models.dart';
import '../domain/auth_password.dart';
import 'auth_api_client.dart';

class AuthRepository {
  const AuthRepository(this._client);

  final AuthApiClient _client;

  Future<VerificationDelivery> register({
    required String displayName,
    required String email,
    required String password,
    required bool marketingOptIn,
  }) async {
    final body = await _client.post(
      'auth/register',
      {
        'displayName': displayName,
        'email': email,
        'password': AuthPassword.normalizeNfc(password),
        'acceptsTerms': true,
        'marketingOptIn': marketingOptIn,
      },
      acceptedStatuses: const {202},
    );
    return VerificationDelivery.fromJson(body);
  }

  Future<VerificationDelivery> resendVerification(String email) async {
    final body = await _client.post(
      'auth/resend-verification',
      {'email': email},
      acceptedStatuses: const {202},
    );
    return VerificationDelivery.fromJson(body);
  }

  Future<AuthSession> verifyEmail({
    required String email,
    required String code,
  }) async {
    final body = await _client.post('auth/verify-email', {
      'email': email,
      'code': code,
    });
    return AuthSession.fromJson(body);
  }

  Future<AuthSession> login({
    required String email,
    required String password,
  }) async {
    final body = await _client.post('auth/login', {
      'email': email,
      'password': AuthPassword.normalizeNfc(password),
    });
    return AuthSession.fromJson(body);
  }

  Future<AuthSession> refresh(String refreshToken) async {
    final body = await _client.post('auth/refresh', {
      'refreshToken': refreshToken,
    });
    return AuthSession.fromJson(body);
  }

  Future<void> logout(String refreshToken) async {
    await _client.post(
      'auth/logout',
      {'refreshToken': refreshToken},
      acceptedStatuses: const {204},
    );
  }
}
