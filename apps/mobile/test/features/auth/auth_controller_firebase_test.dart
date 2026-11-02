import 'dart:async';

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
      expect(firebase.deletedUsers, 0);
      expect(
        container.read(authControllerProvider).value?.pendingEmail,
        'viewer@example.com',
      );
    },
  );

  test(
    'profile synchronization failure deletes only the newly created Firebase user and signs out',
    () async {
      final firebase = _FakeFirebaseGateway();
      final client = MockClient(
        (_) async => http.Response(
          '{"error":{"code":"PROFILE_SYNC_FAILED","message":"Profile synchronization failed.","details":[]}}',
          503,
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
      await container.read(authControllerProvider.future);

      final registered = await container
          .read(authControllerProvider.notifier)
          .register(
            displayName: 'Toby Viewer',
            email: 'viewer@example.com',
            password: 'a long memorable passphrase',
            marketingOptIn: false,
          );

      expect(registered, isFalse);
      expect(firebase.deletedUsers, 1);
      expect(firebase.signOuts, 1);
      expect(container.read(authControllerProvider).hasError, isTrue);
    },
  );

  test(
    'a pre-existing Firebase user is never deleted after registration fails',
    () async {
      final firebase = _FakeFirebaseGateway(
        registrationError: const AuthApiException(
          code: 'EMAIL_ALREADY_IN_USE',
          message: 'An account already exists for this email address.',
        ),
      );
      final client = MockClient(
        (_) async => throw StateError('NestJS must not be called'),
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
      await container.read(authControllerProvider.future);

      final registered = await container
          .read(authControllerProvider.notifier)
          .register(
            displayName: 'Toby Viewer',
            email: 'existing@example.com',
            password: 'a long memorable passphrase',
            marketingOptIn: false,
          );

      expect(registered, isFalse);
      expect(firebase.deletedUsers, 0);
      expect(firebase.signOuts, 0);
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
      expect(firebase.forceRefreshValues, [false]);
    },
  );

  test('authenticated startup force-refreshes once after an auth 401', () async {
    final firebase = _FakeFirebaseGateway(
      initialUser: const FirebaseAuthIdentity(
        uid: 'uid',
        email: 'viewer@example.com',
        emailVerified: true,
      ),
      tokenSequence: ['cached-token', 'refreshed-token'],
    );
    var requests = 0;
    final client = MockClient((request) async {
      requests += 1;
      if (requests == 1) {
        expect(request.headers['authorization'], 'Bearer cached-token');
        return http.Response(
          '{"error":{"code":"AUTH_TOKEN_EXPIRED","message":"Authentication is required.","details":[]}}',
          401,
          headers: {'content-type': 'application/json'},
        );
      }
      expect(request.headers['authorization'], 'Bearer refreshed-token');
      return http.Response(
        '{"id":"profile-1","displayName":"Toby Viewer","email":"viewer@example.com"}',
        200,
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

    final state = await container.read(authControllerProvider.future);

    expect(state.status, AuthStatus.authenticated);
    expect(state.user?.id, 'profile-1');
    expect(requests, 2);
    expect(firebase.forceRefreshValues, [false, true]);
    expect(firebase.signOuts, 0);
  });

  test('authenticated startup stops after a second auth 401', () async {
    final firebase = _FakeFirebaseGateway(
      initialUser: const FirebaseAuthIdentity(
        uid: 'uid',
        email: 'viewer@example.com',
        emailVerified: true,
      ),
    );
    var requests = 0;
    final client = MockClient((_) async {
      requests += 1;
      return http.Response(
        '{"error":{"code":"AUTH_TOKEN_INVALID","message":"Authentication is required.","details":[]}}',
        401,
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

    final state = await container.read(authControllerProvider.future);

    expect(state.status, AuthStatus.unauthenticated);
    expect(requests, 2);
    expect(firebase.forceRefreshValues, [false, true]);
    expect(firebase.signOuts, 1);
  });

  test(
    'restored Firebase user stays signed in when backend bootstrap times out',
    () async {
      final firebase = _FakeFirebaseGateway(
        initialUser: const FirebaseAuthIdentity(
          uid: 'uid',
          email: 'viewer@example.com',
          emailVerified: true,
        ),
      );
      final container = ProviderContainer(
        overrides: [
          firebaseAuthGatewayProvider.overrideWithValue(firebase),
          authApiClientProvider.overrideWithValue(
            AuthApiClient(
              client: MockClient((_) async => throw TimeoutException('slow')),
              baseUri: Uri.parse('https://example.test/api/v1/'),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final restored = await container.read(authControllerProvider.future);

      expect(restored.status, AuthStatus.reconnecting);
      expect(restored.firebaseUid, 'uid');
      expect(firebase.signOuts, 0);
    },
  );

  test('backend retry completes a preserved Firebase session', () async {
    final firebase = _FakeFirebaseGateway(
      initialUser: const FirebaseAuthIdentity(
        uid: 'uid',
        email: 'viewer@example.com',
        emailVerified: true,
      ),
    );
    var requests = 0;
    final container = ProviderContainer(
      overrides: [
        firebaseAuthGatewayProvider.overrideWithValue(firebase),
        authApiClientProvider.overrideWithValue(
          AuthApiClient(
            client: MockClient((_) async {
              requests++;
              if (requests == 1) throw TimeoutException('cold start');
              return http.Response(
                '{"id":"profile-1","displayName":"Toby Viewer","email":"viewer@example.com"}',
                200,
                headers: {'content-type': 'application/json'},
              );
            }),
            baseUri: Uri.parse('https://example.test/api/v1/'),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    expect(
      (await container.read(authControllerProvider.future)).status,
      AuthStatus.reconnecting,
    );

    await container
        .read(authControllerProvider.notifier)
        .retryBackendBootstrap();

    expect(
      container.read(authControllerProvider).value?.status,
      AuthStatus.authenticated,
    );
    expect(requests, 2);
    expect(firebase.signOuts, 0);
  });

  test(
    'login force-refreshes its Firebase token for protected NestJS lookup',
    () async {
      final firebase = _FakeFirebaseGateway();
      final client = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/api/v1/auth/me');
        expect(request.headers['authorization'], 'Bearer firebase-id-token');
        return http.Response(
          '{"id":"profile-1","displayName":"Toby Viewer","email":"viewer@example.com"}',
          200,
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

      final outcome = await container
          .read(authControllerProvider.notifier)
          .login(
            email: 'Viewer@Example.com',
            password: 'a long memorable passphrase',
          );

      expect(outcome, LoginOutcome.authenticated);
      expect(firebase.signInEmail, 'Viewer@Example.com');
      expect(firebase.forceRefreshValues, [true]);
      expect(
        container.read(authControllerProvider).value?.status,
        AuthStatus.authenticated,
      );
    },
  );

  test('one API 401 obtains a new Firebase token and retries once', () async {
    final firebase = _FakeFirebaseGateway(
      tokenSequence: ['first-token', 'refreshed-token'],
    );
    var requests = 0;
    final client = MockClient((request) async {
      requests += 1;
      if (requests == 1) {
        expect(request.headers['authorization'], 'Bearer first-token');
        return http.Response(
          '{"error":{"code":"AUTH_TOKEN_EXPIRED","message":"Authentication is required.","details":[]}}',
          401,
          headers: {'content-type': 'application/json'},
        );
      }
      expect(request.headers['authorization'], 'Bearer refreshed-token');
      return http.Response(
        '{"id":"profile-1","displayName":"Toby Viewer","email":"viewer@example.com"}',
        200,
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

    final outcome = await container
        .read(authControllerProvider.notifier)
        .login(
          email: 'viewer@example.com',
          password: 'a long memorable passphrase',
        );

    expect(outcome, LoginOutcome.authenticated);
    expect(requests, 2);
    expect(firebase.tokenRequests, 2);
    expect(firebase.forceRefreshValues, [true, true]);
    expect(firebase.signOuts, 0);
  });

  test('repeated API 401 stops after one retry and signs out safely', () async {
    final firebase = _FakeFirebaseGateway();
    var requests = 0;
    final client = MockClient((_) async {
      requests += 1;
      return http.Response(
        '{"error":{"code":"AUTH_TOKEN_INVALID","message":"Authentication is required.","details":[]}}',
        401,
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

    final outcome = await container
        .read(authControllerProvider.notifier)
        .login(
          email: 'viewer@example.com',
          password: 'a long memorable passphrase',
        );

    expect(outcome, LoginOutcome.failed);
    expect(requests, 2);
    expect(firebase.tokenRequests, 2);
    expect(firebase.forceRefreshValues, [true, true]);
    expect(firebase.signOuts, 1);
  });

  test('reachable API failure preserves Firebase session for retry', () async {
    final firebase = _FakeFirebaseGateway();
    final container = ProviderContainer(
      overrides: [
        firebaseAuthGatewayProvider.overrideWithValue(firebase),
        authApiClientProvider.overrideWithValue(
          AuthApiClient(
            client: MockClient(
              (_) async => throw http.ClientException('blocked'),
            ),
            baseUri: Uri.parse('https://example.test/api/v1/'),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container.read(authControllerProvider.future);

    final outcome = await container
        .read(authControllerProvider.notifier)
        .login(
          email: 'viewer@example.com',
          password: 'a long memorable passphrase',
        );

    expect(outcome, LoginOutcome.reconnecting);
    final restored = container.read(authControllerProvider).value!;
    expect(restored.status, AuthStatus.reconnecting);
    expect(restored.reconnectMessage, isNot(contains('offline')));
    expect(firebase.forceRefreshValues, [true]);
    expect(firebase.signOuts, 0);
  });

  test(
    'successful Firebase login with backend timeout opens reconnecting state',
    () async {
      final firebase = _FakeFirebaseGateway();
      final container = ProviderContainer(
        overrides: [
          firebaseAuthGatewayProvider.overrideWithValue(firebase),
          authApiClientProvider.overrideWithValue(
            AuthApiClient(
              client: MockClient((_) async => throw TimeoutException('slow')),
              baseUri: Uri.parse('https://example.test/api/v1/'),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(authControllerProvider.future);

      final outcome = await container
          .read(authControllerProvider.notifier)
          .login(
            email: 'viewer@example.com',
            password: 'a long memorable passphrase',
          );

      expect(outcome, LoginOutcome.reconnecting);
      expect(
        container.read(authControllerProvider).value?.status,
        AuthStatus.reconnecting,
      );
      expect(firebase.signOuts, 0);
    },
  );

  test('sign out clears authenticated application state', () async {
    final firebase = _FakeFirebaseGateway(
      initialUser: const FirebaseAuthIdentity(
        uid: 'uid',
        email: 'viewer@example.com',
        emailVerified: true,
      ),
    );
    final client = MockClient(
      (_) async => http.Response(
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
    await container.read(authControllerProvider.future);

    await container.read(authControllerProvider.notifier).signOut();

    expect(firebase.signOuts, 1);
    expect(
      container.read(authControllerProvider).value?.status,
      AuthStatus.unauthenticated,
    );
  });

  test(
    'account deletion uses the verified owner token and clears local state',
    () async {
      final firebase = _FakeFirebaseGateway(
        initialUser: const FirebaseAuthIdentity(
          uid: 'uid',
          email: 'viewer@example.com',
          emailVerified: true,
        ),
      );
      var deletionRequests = 0;
      final client = MockClient((request) async {
        if (request.method == 'GET') {
          return http.Response(
            '{"id":"profile-1","displayName":"Toby Viewer","email":"viewer@example.com"}',
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        expect(request.method, 'DELETE');
        expect(request.url.path, '/api/v1/auth/account');
        expect(request.headers['authorization'], 'Bearer firebase-id-token');
        expect(request.body, '{"confirmation":"DELETE"}');
        deletionRequests++;
        return http.Response(
          '{"deleted":true}',
          200,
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
      var localCleanupCalls = 0;

      await container
          .read(authControllerProvider.notifier)
          .deleteAccount(
            clearLocalAccountData: () async {
              localCleanupCalls++;
            },
          );

      expect(deletionRequests, 1);
      expect(localCleanupCalls, 1);
      expect(firebase.forceRefreshValues, [false, true]);
      expect(firebase.signOuts, 1);
      expect(
        container.read(authControllerProvider).value?.status,
        AuthStatus.unauthenticated,
      );
    },
  );

  test('failed account deletion keeps the authenticated session intact', () async {
    final firebase = _FakeFirebaseGateway(
      initialUser: const FirebaseAuthIdentity(
        uid: 'uid',
        email: 'viewer@example.com',
        emailVerified: true,
      ),
    );
    final client = MockClient((request) async {
      if (request.method == 'GET') {
        return http.Response(
          '{"id":"profile-1","displayName":"Toby Viewer","email":"viewer@example.com"}',
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response(
        '{"error":{"code":"ACCOUNT_DELETION_RETRY_REQUIRED","message":"Try again.","details":[]}}',
        503,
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
    var localCleanupCalls = 0;

    await expectLater(
      container
          .read(authControllerProvider.notifier)
          .deleteAccount(
            clearLocalAccountData: () async {
              localCleanupCalls++;
            },
          ),
      throwsA(isA<AuthApiException>()),
    );

    expect(localCleanupCalls, 0);
    expect(firebase.signOuts, 0);
    expect(
      container.read(authControllerProvider).value?.status,
      AuthStatus.authenticated,
    );
  });
}

class _FakeFirebaseGateway implements FirebaseAuthGateway {
  _FakeFirebaseGateway({
    this.initialUser,
    this.registrationError,
    this.tokenSequence = const [],
  });

  final FirebaseAuthIdentity? initialUser;
  final Object? registrationError;
  final List<String> tokenSequence;
  String? registrationEmail;
  var verificationEmailsSent = 0;
  var deletedUsers = 0;
  var signOuts = 0;
  String? signInEmail;
  final forceRefreshValues = <bool>[];
  var tokenRequests = 0;

  @override
  Future<void> deleteCurrentUser() async => deletedUsers += 1;

  @override
  Future<String> getIdToken({bool forceRefresh = false}) async {
    forceRefreshValues.add(forceRefresh);
    final index = tokenRequests;
    tokenRequests += 1;
    if (index < tokenSequence.length) {
      return tokenSequence[index];
    }
    return 'firebase-id-token';
  }

  @override
  Future<FirebaseAuthIdentity?> reloadCurrentUser() async => initialUser;

  @override
  Future<FirebaseAuthIdentity> register({
    required String email,
    required String password,
    required String displayName,
  }) async {
    if (registrationError case final error?) throw error;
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
  }) async {
    signInEmail = email;
    return initialUser ??
        const FirebaseAuthIdentity(
          uid: 'uid',
          email: 'viewer@example.com',
          emailVerified: true,
        );
  }

  @override
  Future<void> signOut() async => signOuts += 1;

  @override
  Future<FirebaseAuthIdentity?> waitForInitialUser() async => initialUser;
}
