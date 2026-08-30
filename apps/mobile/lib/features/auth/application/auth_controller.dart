import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../data/auth_api_client.dart';
import '../data/auth_repository.dart';
import '../data/firebase_auth_gateway.dart';
import '../domain/auth_models.dart';

final authApiClientProvider = Provider<AuthApiClient>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return AuthApiClient(client: client);
});

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(ref.watch(authApiClientProvider)),
);

final firebaseAuthGatewayProvider = Provider<FirebaseAuthGateway>(
  (ref) => DefaultFirebaseAuthGateway(FirebaseAuth.instance),
);

final authControllerProvider = AsyncNotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

enum LoginOutcome { authenticated, verificationRequired, failed }

class AuthController extends AsyncNotifier<AuthState> {
  late final AuthRepository _repository;
  late final FirebaseAuthGateway _firebase;

  @override
  Future<AuthState> build() async {
    _repository = ref.read(authRepositoryProvider);
    _firebase = ref.read(firebaseAuthGatewayProvider);

    try {
      final identity = await _firebase.waitForInitialUser();
      if (identity == null) {
        return const AuthState.unauthenticated();
      }
      if (!identity.emailVerified) {
        return AuthState.awaitingVerification(email: identity.email);
      }
      final user = await _loadCurrentUserWithFreshToken();
      return AuthState.authenticated(user);
    } catch (_) {
      await _safeFirebaseSignOut();
      return const AuthState.unauthenticated();
    }
  }

  Future<bool> register({
    required String displayName,
    required String email,
    required String password,
    required bool marketingOptIn,
  }) async {
    state = const AsyncLoading();
    var createdNewFirebaseUser = false;
    var profileSynchronized = false;
    try {
      final identity = await _firebase.register(
        displayName: displayName,
        email: email,
        password: password,
      );
      createdNewFirebaseUser = true;
      final token = await _firebase.getIdToken(forceRefresh: true);
      await _repository.syncProfile(
        idToken: token,
        displayName: displayName,
        marketingOptIn: marketingOptIn,
      );
      profileSynchronized = true;
      await _firebase.resendVerificationEmail();
      state = AsyncData(AuthState.awaitingVerification(email: identity.email));
      return true;
    } catch (error, stackTrace) {
      if (createdNewFirebaseUser && !profileSynchronized) {
        await _rollbackNewFirebaseUser();
      }
      state = AsyncError(error, stackTrace);
      return false;
    }
  }

  Future<void> _rollbackNewFirebaseUser() async {
    try {
      await _firebase.deleteCurrentUser();
    } catch (_) {
      // Preserve the profile-sync failure while still clearing local auth.
    } finally {
      await _safeFirebaseSignOut();
    }
  }

  Future<bool> resendVerification() async {
    final email = switch (state) {
      AsyncData(:final value) => value.pendingEmail,
      _ => null,
    };
    state = const AsyncLoading();
    try {
      await _firebase.resendVerificationEmail();
      final identity = await _firebase.reloadCurrentUser();
      state = AsyncData(
        AuthState.awaitingVerification(email: identity?.email ?? email ?? ''),
      );
      return true;
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      return false;
    }
  }

  Future<bool> checkEmailVerification() async {
    state = const AsyncLoading();
    try {
      final identity = await _firebase.reloadCurrentUser();
      if (identity == null) {
        state = const AsyncData(AuthState.unauthenticated());
        return false;
      }
      if (!identity.emailVerified) {
        state = AsyncData(
          AuthState.awaitingVerification(email: identity.email),
        );
        return false;
      }
      final user = await _loadCurrentUserWithFreshToken();
      state = AsyncData(AuthState.authenticated(user));
      return true;
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      return false;
    }
  }

  Future<LoginOutcome> login({
    required String email,
    required String password,
  }) async {
    state = const AsyncLoading();
    try {
      final identity = await _firebase.signIn(email: email, password: password);
      if (!identity.emailVerified) {
        state = AsyncData(
          AuthState.awaitingVerification(email: identity.email),
        );
        return LoginOutcome.verificationRequired;
      }
      final user = await _loadCurrentUserWithFreshToken();
      state = AsyncData(AuthState.authenticated(user));
      return LoginOutcome.authenticated;
    } catch (error, stackTrace) {
      if (_isAuthenticationRejection(error)) {
        await _safeFirebaseSignOut();
      }
      state = AsyncError(error, stackTrace);
      return LoginOutcome.failed;
    }
  }

  Future<bool> sendPasswordResetEmail(String email) async {
    try {
      await _firebase.sendPasswordResetEmail(email);
      return true;
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      return false;
    }
  }

  Future<void> signOut() async {
    state = const AsyncLoading();
    await _safeFirebaseSignOut();
    state = const AsyncData(AuthState.unauthenticated());
  }

  Future<void> _safeFirebaseSignOut() async {
    try {
      await _firebase.signOut();
    } catch (_) {
      // The local app still returns to an unauthenticated state.
    }
  }

  Future<AuthUser> _loadCurrentUserWithFreshToken() async {
    final token = await _firebase.getIdToken(forceRefresh: true);
    try {
      return await _repository.getCurrentUser(token);
    } on AuthApiException catch (error) {
      if (!_isAuthenticationRejection(error)) {
        rethrow;
      }
      final refreshedToken = await _firebase.getIdToken(forceRefresh: true);
      return _repository.getCurrentUser(refreshedToken);
    }
  }

  bool _isAuthenticationRejection(Object error) {
    return error is AuthApiException &&
        const {
          'UNAUTHORIZED',
          'AUTH_TOKEN_MISSING',
          'AUTH_TOKEN_MALFORMED',
          'AUTH_TOKEN_EXPIRED',
          'AUTH_TOKEN_REVOKED',
          'AUTH_TOKEN_INVALID',
          'AUTH_TOKEN_PROJECT_MISMATCH',
          'AUTH_TOKEN_NOT_YET_VALID',
          'AUTH_TOKEN_SIGNATURE_INVALID',
          'AUTH_ADMIN_CONFIGURATION_ERROR',
        }.contains(error.code);
  }
}
