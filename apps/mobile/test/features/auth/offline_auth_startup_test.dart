import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:toby_tv/features/auth/application/auth_controller.dart';
import 'package:toby_tv/features/auth/data/auth_api_client.dart';
import 'package:toby_tv/features/auth/data/firebase_auth_gateway.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';
import 'package:toby_tv/features/product/application/connectivity_status.dart';
import 'package:toby_tv/features/product/application/offline_session_cache.dart';
import 'package:toby_tv/features/product/presentation/offline_banner.dart';
import 'package:toby_tv/features/profile/domain/viewing_profile.dart';

const _identity = FirebaseAuthIdentity(
  uid: 'firebase-user-1',
  email: 'viewer@example.com',
  emailVerified: true,
);
const _user = AuthUser(
  id: 'user-1',
  displayName: 'Toby Viewer',
  email: 'viewer@example.com',
);

void main() {
  test(
    'previously authenticated user starts offline without token refresh or API',
    () async {
      final firebase = _Firebase(initialUser: _identity);
      final cache = _MemoryOfflineSessionCache(
        const OfflineSessionSnapshot(
          firebaseUid: 'firebase-user-1',
          user: _user,
        ),
      );
      var apiRequests = 0;
      final container = _container(
        firebase: firebase,
        cache: cache,
        online: false,
        client: MockClient((_) async {
          apiRequests += 1;
          throw StateError('Offline startup must not call NestJS.');
        }),
      );
      addTearDown(container.dispose);

      final state = await container.read(authControllerProvider.future);

      expect(state.status, AuthStatus.authenticated);
      expect(state.isOffline, isTrue);
      expect(state.user?.id, 'user-1');
      expect(firebase.tokenRequests, 0);
      expect(firebase.forceRefreshValues, isEmpty);
      expect(apiRequests, 0);
    },
  );

  testWidgets(
    'offline banner revalidates the session when connectivity returns',
    (tester) async {
      final connectivity = _Connectivity(false);
      final controller = _RevalidationController();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            connectivityStatusGatewayProvider.overrideWithValue(connectivity),
            authControllerProvider.overrideWith(() => controller),
          ],
          child: const MaterialApp(home: GlobalOfflineBanner()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Offline'), findsOneWidget);

      connectivity.setOnline(true);
      await tester.pumpAndSettle();

      expect(controller.revalidationRequests, 1);
      connectivity.dispose();
    },
  );

  test('signed-out offline sign-in gives a clear offline message', () async {
    final firebase = _Firebase();
    final container = _container(
      firebase: firebase,
      cache: _MemoryOfflineSessionCache(),
      online: false,
      client: MockClient((_) async => throw StateError('Unexpected API call')),
    );
    addTearDown(container.dispose);
    await container.read(authControllerProvider.future);

    final outcome = await container
        .read(authControllerProvider.notifier)
        .login(email: 'viewer@example.com', password: 'not-stored');

    expect(outcome, LoginOutcome.failed);
    expect(firebase.signInRequests, 0);
    final error = container.read(authControllerProvider).error;
    expect(error, isA<AuthApiException>());
    expect(
      (error! as AuthApiException).message,
      "You're offline. Connect to the internet to sign in.",
    );
  });

  test(
    'ordinary API network failure restores cache without fatal state',
    () async {
      final firebase = _Firebase(initialUser: _identity);
      final container = _container(
        firebase: firebase,
        cache: _MemoryOfflineSessionCache(
          const OfflineSessionSnapshot(
            firebaseUid: 'firebase-user-1',
            user: _user,
          ),
        ),
        online: true,
        client: MockClient((_) async => throw http.ClientException('offline')),
      );
      addTearDown(container.dispose);

      final state = await container.read(authControllerProvider.future);

      expect(state.status, AuthStatus.authenticated);
      expect(state.isOffline, isTrue);
      expect(container.read(authControllerProvider).hasError, isFalse);
      expect(firebase.forceRefreshValues, [false]);
      expect(firebase.signOuts, 0);
    },
  );

  test(
    'mismatched cache is rejected without discarding Firebase login',
    () async {
      final firebase = _Firebase(initialUser: _identity);
      final container = _container(
        firebase: firebase,
        cache: _MemoryOfflineSessionCache(
          const OfflineSessionSnapshot(
            firebaseUid: 'different-firebase-user',
            user: _user,
          ),
        ),
        online: false,
        client: MockClient(
          (_) async => throw StateError('Unexpected API call'),
        ),
      );
      addTearDown(container.dispose);

      final state = await container.read(authControllerProvider.future);

      expect(state.status, AuthStatus.reconnecting);
      expect(state.firebaseUid, _identity.uid);
      expect(firebase.tokenRequests, 0);
      expect(firebase.signOuts, 0);
    },
  );

  test(
    'connectivity restoration resumes normal Firebase and API validation',
    () async {
      final firebase = _Firebase(initialUser: _identity);
      final connectivity = _Connectivity(false);
      final container = _container(
        firebase: firebase,
        cache: _MemoryOfflineSessionCache(
          const OfflineSessionSnapshot(
            firebaseUid: 'firebase-user-1',
            user: _user,
          ),
        ),
        connectivity: connectivity,
        client: MockClient(
          (_) async => http.Response(
            '{"id":"user-1","displayName":"Toby Viewer","email":"viewer@example.com"}',
            200,
            headers: {'content-type': 'application/json'},
          ),
        ),
      );
      addTearDown(() {
        container.dispose();
        connectivity.dispose();
      });
      expect(
        (await container.read(authControllerProvider.future)).isOffline,
        isTrue,
      );
      connectivity.setOnline(true);
      await container
          .read(authControllerProvider.notifier)
          .revalidateOnlineSession();

      final state = container.read(authControllerProvider).value!;
      expect(state.status, AuthStatus.authenticated);
      expect(state.isOffline, isFalse);
      expect(firebase.tokenRequests, 1);
      expect(firebase.forceRefreshValues, [false]);
    },
  );
}

ProviderContainer _container({
  required _Firebase firebase,
  required _MemoryOfflineSessionCache cache,
  bool? online,
  _Connectivity? connectivity,
  required http.Client client,
}) => ProviderContainer(
  overrides: [
    firebaseAuthGatewayProvider.overrideWithValue(firebase),
    offlineSessionCacheProvider.overrideWithValue(cache),
    connectivityStatusGatewayProvider.overrideWithValue(
      connectivity ?? _Connectivity(online!),
    ),
    authApiClientProvider.overrideWithValue(
      AuthApiClient(
        client: client,
        baseUri: Uri.parse('https://example.test/api/v1/'),
      ),
    ),
  ],
);

class _Connectivity implements ConnectivityStatusGateway {
  _Connectivity(this.online);
  bool online;
  final _changes = StreamController<bool>.broadcast();

  @override
  Future<bool> isOnline() async => online;

  @override
  Stream<bool> watch() => _changes.stream;

  void setOnline(bool value) {
    online = value;
    _changes.add(value);
  }

  void dispose() => _changes.close();
}

class _MemoryOfflineSessionCache implements OfflineSessionCache {
  _MemoryOfflineSessionCache([this.snapshot]);
  OfflineSessionSnapshot? snapshot;

  @override
  Future<void> clear() async => snapshot = null;

  @override
  Future<OfflineSessionSnapshot?> read() async => snapshot;

  @override
  Future<void> saveIdentity({
    required String firebaseUid,
    required AuthUser user,
  }) async {
    snapshot = OfflineSessionSnapshot(
      firebaseUid: firebaseUid,
      user: user,
      profile: snapshot?.firebaseUid == firebaseUid ? snapshot?.profile : null,
    );
  }

  @override
  Future<void> saveProfile({
    required String firebaseUid,
    required ViewingProfile profile,
  }) async {}
}

class _Firebase implements FirebaseAuthGateway {
  _Firebase({this.initialUser});
  final FirebaseAuthIdentity? initialUser;
  var tokenRequests = 0;
  var signInRequests = 0;
  var signOuts = 0;
  final forceRefreshValues = <bool>[];

  @override
  Future<void> deleteCurrentUser() async {}

  @override
  Future<String> getIdToken({bool forceRefresh = false}) async {
    tokenRequests += 1;
    forceRefreshValues.add(forceRefresh);
    return 'test-token';
  }

  @override
  Future<FirebaseAuthIdentity?> reloadCurrentUser() async => initialUser;

  @override
  Future<FirebaseAuthIdentity> register({
    required String email,
    required String password,
    required String displayName,
  }) async => _identity;

  @override
  Future<void> resendVerificationEmail() async {}

  @override
  Future<void> sendPasswordResetEmail(String email) async {}

  @override
  Future<FirebaseAuthIdentity> signIn({
    required String email,
    required String password,
  }) async {
    signInRequests += 1;
    return _identity;
  }

  @override
  Future<void> signOut() async => signOuts += 1;

  @override
  Future<FirebaseAuthIdentity?> waitForInitialUser() async => initialUser;
}

class _RevalidationController extends AuthController {
  var revalidationRequests = 0;

  @override
  Future<AuthState> build() async => const AuthState.authenticated(
    _user,
    firebaseUid: 'firebase-user-1',
    isOffline: true,
  );

  @override
  Future<void> revalidateOnlineSession() async {
    revalidationRequests += 1;
  }
}
