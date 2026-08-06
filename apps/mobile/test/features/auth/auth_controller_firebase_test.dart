import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:toby_tv/features/auth/application/auth_controller.dart';
import 'package:toby_tv/features/auth/data/auth_api_client.dart';
import 'package:toby_tv/features/auth/data/firebase_auth_gateway.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';

void main() {
  test(
    'registration uses Firebase then synchronizes the NestJS profile',
    () async {
      final firebase = _FakeFirebaseGateway();
      final client = MockClient((request) async {
        expect(request.url.path, '/api/v1/auth/profile');
        expect(request.headers['authorization'], 'Bearer firebase-id-token');
        expect(request.body, isNot(contains('password')));
        return http.Response(
          '{"id":"profile-1","displayName":"Toby Viewer","email":"viewer@example.com"}',
          201,
          headers: {'content-type': 'application/json'},
        );
      });
      final container = ProviderContainer(
        overrides: [
          firebaseAuthGatewayProvider.overrideWithValue(firebase),
          authApiClientProvider.overrideWithValue(
            AuthApiClient(
              client: client,
              baseUri: Uri.parse('https://example.test/api/v1/'),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(authControllerProvider.future);

      final registered = await container
          .read(authControllerProvider.notifier)
          .register(
            displayName: 'Toby Viewer',
            email: 'Viewer@Example.com',
            password: 'a long memorable passphrase',
            marketingOptIn: true,
          );

      expect(registered, isTrue);
      expect(firebase.registrationEmail, 'Viewer@Example.com');
      expect(firebase.verificationEmailsSent, 1);
      expect(
        container.read(authControllerProvider).value?.pendingEmail,
        'viewer@example.com',
      );
    },
  );

  test(
    'verified Firebase restoration loads the protected NestJS profile',
    () async {
      final firebase = _FakeFirebaseGateway(
        initialUser: const FirebaseAuthIdentity(
          uid: 'uid',
          email: 'viewer@example.com',
          emailVerified: true,
        ),
      );
      final client = MockClient(
        (request) async => http.Response(
          '{"id":"profile-1","displayName":"Toby Viewer","email":"viewer@example.com"}',
          200,
          headers: {'content-type': 'application/json'},
        ),
      );
      final container = ProviderContainer(
        overrides: [
          firebaseAuthGatewayProvider.overrideWithValue(firebase),
          authApiClientProvider.overrideWithValue(
            AuthApiClient(
              client: client,
              baseUri: Uri.parse('https://example.test/api/v1/'),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final state = await container.read(authControllerProvider.future);
      expect(state.status, AuthStatus.authenticated);
      expect(state.user?.id, 'profile-1');
    },
  );
}

class _FakeFirebaseGateway implements FirebaseAuthGateway {
  _FakeFirebaseGateway({this.initialUser});

  final FirebaseAuthIdentity? initialUser;
  String? registrationEmail;
  var verificationEmailsSent = 0;

  @override
  Future<String> getIdToken({bool forceRefresh = false}) async =>
      'firebase-id-token';

  @override
  Future<FirebaseAuthIdentity?> reloadCurrentUser() async => initialUser;

  @override
  Future<FirebaseAuthIdentity> register({
    required String email,
    required String password,
    required String displayName,
  }) async {
    registrationEmail = email;
    return const FirebaseAuthIdentity(
      uid: 'uid',
      email: 'viewer@example.com',
      emailVerified: false,
    );
  }

  @override
  Future<void> resendVerificationEmail() async => verificationEmailsSent += 1;

  @override
  Future<void> sendPasswordResetEmail(String email) async {}

  @override
  Future<FirebaseAuthIdentity> signIn({
    required String email,
    required String password,
  }) async =>
      initialUser ??
      const FirebaseAuthIdentity(
        uid: 'uid',
        email: 'viewer@example.com',
        emailVerified: true,
      );

  @override
  Future<void> signOut() async {}

  @override
  Future<FirebaseAuthIdentity?> waitForInitialUser() async => initialUser;
}
