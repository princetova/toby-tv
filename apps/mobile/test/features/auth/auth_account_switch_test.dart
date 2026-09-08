import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/auth/application/auth_controller.dart';
import 'package:toby_tv/features/auth/data/auth_api_client.dart';
import 'package:toby_tv/features/auth/data/firebase_auth_gateway.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';
import 'package:toby_tv/features/auth/presentation/sign_in_password_screen.dart';
import 'package:toby_tv/features/product/application/connectivity_status.dart';
import 'package:toby_tv/features/product/application/offline_session_cache.dart';
import 'package:toby_tv/features/profile/domain/viewing_profile.dart';

void main() {
  testWidgets('new account password screen never inherits A credential error', (
    tester,
  ) async {
    final firebase = _Firebase(
      onSignIn: (email) async => throw const AuthApiException(
        code: 'INVALID_CREDENTIALS',
        message: 'The email or password is incorrect.',
      ),
    );
    final container = _container(firebase, (_) async => _success('unused'));
    addTearDown(container.dispose);
    await container.read(authControllerProvider.future);

    await _pumpPassword(tester, container, email: 'a@example.com');
    await _submitPassword(tester, 'wrong password');
    expect(find.text('The email or password is incorrect.'), findsOneWidget);

    await _pumpPassword(tester, container, email: 'b@example.com');
    expect(find.byKey(const ValueKey('auth-error-banner')), findsNothing);
    expect(
      find.text('Complete account setup before continuing.'),
      findsNothing,
    );
  });

  testWidgets('password edits clear credentials but retain network feedback', (
    tester,
  ) async {
    var networkFailure = false;
    final firebase = _Firebase(
      onSignIn: (email) async {
        throw networkFailure
            ? const AuthApiException(
                code: 'NETWORK_ERROR',
                message: 'Unable to reach Firebase.',
              )
            : const AuthApiException(
                code: 'INVALID_CREDENTIALS',
                message: 'The email or password is incorrect.',
              );
      },
    );
    final container = _container(firebase, (_) async => _success('unused'));
    addTearDown(container.dispose);
    await container.read(authControllerProvider.future);
    await _pumpPassword(tester, container, email: 'viewer@example.com');

    await _submitPassword(tester, 'wrong password');
    expect(find.byKey(const ValueKey('auth-error-banner')), findsOneWidget);
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey('sign-in-password')),
        matching: find.byType(EditableText),
      ),
      'correcting password',
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('auth-error-banner')), findsNothing);

    networkFailure = true;
    await tester.tap(find.text('Sign In'));
    await tester.pumpAndSettle();
    expect(
      find.text("You're offline. Connect to the internet to sign in."),
      findsOneWidget,
    );
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey('sign-in-password')),
        matching: find.byType(EditableText),
      ),
      'another correction',
    );
    await tester.pump();
    expect(
      find.text("You're offline. Connect to the internet to sign in."),
      findsOneWidget,
    );
  });

  testWidgets('authoritative incomplete setup routes without a password banner', (
    tester,
  ) async {
    final firebase = _Firebase(onSignIn: _identityFor);
    final container = _container(
      firebase,
      (request) async => http.Response(
        '{"error":{"code":"PROFILE_NOT_FOUND","message":"Complete account setup before continuing.","details":[]}}',
        404,
        headers: {'content-type': 'application/json'},
      ),
    );
    addTearDown(container.dispose);
    await container.read(authControllerProvider.future);
    String? setupEmail;
    await _pumpPassword(
      tester,
      container,
      email: 'setup@example.com',
      onAccountSetupRequired: (email) => setupEmail = email,
    );

    await _submitPassword(tester, 'valid password');

    expect(setupEmail, 'setup@example.com');
    expect(find.byKey(const ValueKey('auth-error-banner')), findsNothing);
    expect(
      container.read(authControllerProvider).value?.requiresAccountSetup,
      isTrue,
    );
  });

  testWidgets('leaving password screen clears transient presentation', (
    tester,
  ) async {
    final firebase = _Firebase(
      onSignIn: (email) async => throw const AuthApiException(
        code: 'INVALID_CREDENTIALS',
        message: 'The email or password is incorrect.',
      ),
    );
    final container = _container(firebase, (_) async => _success('unused'));
    addTearDown(container.dispose);
    await container.read(authControllerProvider.future);
    await _pumpPassword(tester, container, email: 'viewer@example.com');
    await _submitPassword(tester, 'wrong password');
    expect(container.read(authControllerProvider).hasError, isTrue);

    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    await tester.pump();

    expect(container.read(authControllerProvider).hasError, isFalse);
  });

  test('late Account A setup response cannot overwrite Account B', () async {
    final aResponse = Completer<http.Response>();
    final aRequested = Completer<void>();
    final firebase = _Firebase(onSignIn: _identityFor);
    final container = _container(firebase, (request) {
      if (request.headers['authorization'] == 'Bearer token-a') {
        if (!aRequested.isCompleted) aRequested.complete();
        return aResponse.future;
      }
      return Future.value(_success('b'));
    });
    addTearDown(container.dispose);
    await container.read(authControllerProvider.future);
    final controller = container.read(authControllerProvider.notifier);

    final aContext = controller.beginSignInContext('a@example.com');
    final first = controller.login(
      email: 'a@example.com',
      password: 'password a',
      contextId: aContext,
    );
    await aRequested.future;
    final bContext = controller.beginSignInContext('b@example.com');
    final second = controller.login(
      email: 'b@example.com',
      password: 'password b',
      contextId: bContext,
    );
    aResponse.complete(
      http.Response(
        '{"error":{"code":"PROFILE_NOT_FOUND","message":"Complete account setup before continuing.","details":[]}}',
        404,
        headers: {'content-type': 'application/json'},
      ),
    );

    expect(await first, LoginOutcome.superseded);
    expect(await second, LoginOutcome.authenticated);
    expect(
      container.read(authControllerProvider).value?.user?.email,
      'b@example.com',
    );
    expect(firebase.signInEmails, ['a@example.com', 'b@example.com']);
  });

  test('second attempt wins when the first response completes late', () async {
    final firstResponse = Completer<http.Response>();
    final firstRequested = Completer<void>();
    var requests = 0;
    final firebase = _Firebase(onSignIn: _identityFor);
    final container = _container(firebase, (_) {
      requests += 1;
      if (requests == 1) {
        firstRequested.complete();
        return firstResponse.future;
      }
      return Future.value(_success('new'));
    });
    addTearDown(container.dispose);
    await container.read(authControllerProvider.future);
    final controller = container.read(authControllerProvider.notifier);
    final context = controller.beginSignInContext('same@example.com');

    final first = controller.login(
      email: 'same@example.com',
      password: 'old password',
      contextId: context,
    );
    await firstRequested.future;
    final second = controller.login(
      email: 'same@example.com',
      password: 'new password',
      contextId: context,
    );
    firstResponse.complete(_success('old'));

    expect(await first, LoginOutcome.superseded);
    expect(await second, LoginOutcome.authenticated);
    expect(
      container.read(authControllerProvider).value?.user?.displayName,
      'new',
    );
  });

  test('verified incomplete account can finish existing server setup', () async {
    var profileCreated = false;
    final firebase = _Firebase(onSignIn: _identityFor);
    final container = _container(firebase, (request) async {
      if (request.method == 'GET') {
        return http.Response(
          '{"error":{"code":"PROFILE_NOT_FOUND","message":"Complete account setup before continuing.","details":[]}}',
          404,
          headers: {'content-type': 'application/json'},
        );
      }
      profileCreated = true;
      return http.Response(
        '{"id":"profile-setup","displayName":"Setup Viewer","email":"setup@example.com"}',
        201,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(container.dispose);
    await container.read(authControllerProvider.future);
    final controller = container.read(authControllerProvider.notifier);
    final context = controller.beginSignInContext('setup@example.com');
    expect(
      await controller.login(
        email: 'setup@example.com',
        password: 'valid password',
        contextId: context,
      ),
      LoginOutcome.accountSetupRequired,
    );

    expect(
      await controller.completeAccountSetup(
        displayName: 'Setup Viewer',
        marketingOptIn: false,
      ),
      isTrue,
    );
    expect(profileCreated, isTrue);
    expect(
      container.read(authControllerProvider).value?.isAuthenticated,
      isTrue,
    );
    expect(container.read(authControllerProvider).hasError, isFalse);
  });
}

Future<void> _pumpPassword(
  WidgetTester tester,
  ProviderContainer container, {
  required String email,
  ValueChanged<String>? onAccountSetupRequired,
}) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: AppTheme.dark,
        home: SignInPasswordScreen(
          email: email,
          onSignedIn: () {},
          onVerificationRequired: (_) {},
          onAccountSetupRequired: onAccountSetupRequired ?? (_) {},
          onChangeEmail: () {},
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _submitPassword(WidgetTester tester, String password) async {
  await tester.enterText(
    find.descendant(
      of: find.byKey(const ValueKey('sign-in-password')),
      matching: find.byType(EditableText),
    ),
    password,
  );
  await tester.tap(find.text('Sign In'));
  await tester.pumpAndSettle();
}

ProviderContainer _container(
  _Firebase firebase,
  Future<http.Response> Function(http.Request request) handler,
) => ProviderContainer(
  overrides: [
    firebaseAuthGatewayProvider.overrideWithValue(firebase),
    offlineSessionCacheProvider.overrideWithValue(_OfflineCache()),
    connectivityStatusGatewayProvider.overrideWithValue(_Connectivity()),
    authApiClientProvider.overrideWithValue(
      AuthApiClient(
        client: MockClient(handler),
        baseUri: Uri.parse('https://example.test/api/v1/'),
      ),
    ),
  ],
);

Future<FirebaseAuthIdentity> _identityFor(String email) async =>
    FirebaseAuthIdentity(
      uid: email.split('@').first,
      email: email,
      emailVerified: true,
    );

http.Response _success(String name) => http.Response(
  '{"id":"profile-$name","displayName":"$name","email":"$name@example.com"}',
  200,
  headers: {'content-type': 'application/json'},
);

class _Firebase implements FirebaseAuthGateway {
  _Firebase({required this.onSignIn});

  final Future<FirebaseAuthIdentity> Function(String email) onSignIn;
  final signInEmails = <String>[];
  FirebaseAuthIdentity? current;

  @override
  Future<FirebaseAuthIdentity> signIn({
    required String email,
    required String password,
  }) async {
    final normalized = email.trim().toLowerCase();
    signInEmails.add(normalized);
    final identity = await onSignIn(normalized);
    current = identity;
    return identity;
  }

  @override
  Future<String> getIdToken({bool forceRefresh = false}) async {
    final identity = current;
    if (identity == null) throw StateError('No current Firebase identity.');
    return 'token-${identity.uid}';
  }

  @override
  Future<FirebaseAuthIdentity?> reloadCurrentUser() async => current;

  @override
  Future<void> signOut() async => current = null;

  @override
  Future<FirebaseAuthIdentity?> waitForInitialUser() async => null;

  @override
  Future<void> deleteCurrentUser() async {}

  @override
  Future<FirebaseAuthIdentity> register({
    required String email,
    required String password,
    required String displayName,
  }) => throw UnimplementedError();

  @override
  Future<void> resendVerificationEmail() async {}

  @override
  Future<void> sendPasswordResetEmail(String email) async {}
}

class _Connectivity implements ConnectivityStatusGateway {
  @override
  Future<bool> isOnline() async => true;

  @override
  Stream<bool> watch() => const Stream.empty();
}

class _OfflineCache implements OfflineSessionCache {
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
    snapshot = OfflineSessionSnapshot(firebaseUid: firebaseUid, user: user);
  }

  @override
  Future<void> saveProfile({
    required String firebaseUid,
    required ViewingProfile profile,
  }) async {}
}
