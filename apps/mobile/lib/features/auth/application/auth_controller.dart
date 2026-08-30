import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../data/auth_api_client.dart';
import '../data/auth_repository.dart';
import '../data/firebase_auth_gateway.dart';
import '../domain/auth_models.dart';
import '../../product/application/connectivity_status.dart';
import '../../product/application/offline_session_cache.dart';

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
  late final OfflineSessionCache _offlineCache;
  late final ConnectivityStatusGateway _connectivity;
  var _usingOfflineSession = false;
  var _revalidating = false;

  @override
  Future<AuthState> build() async {
    _repository = ref.read(authRepositoryProvider);
    _firebase = ref.read(firebaseAuthGatewayProvider);
    _offlineCache = ref.read(offlineSessionCacheProvider);
    _connectivity = ref.read(connectivityStatusGatewayProvider);
    try {
      final identity = await _firebase.waitForInitialUser();
      if (identity == null) {
        await _offlineCache.clear();
        return const AuthState.unauthenticated();
      }
      if (!identity.emailVerified) {
        return AuthState.awaitingVerification(email: identity.email);
      }
      if (!await _isOnline()) {
        return await _restoreOfflineSession(identity);
      }
      try {
        return await _loadAndCacheCurrentUser(identity);
      } catch (error) {
        if (_isNetworkFailure(error)) {
          return _restoreOfflineSession(identity);
        }
        if (_isAuthenticationRejection(error)) {
          await _offlineCache.clear();
          await _safeFirebaseSignOut();
        }
        return const AuthState.unauthenticated();
      }
    } catch (_) {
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
      await _offlineCache.saveIdentity(firebaseUid: identity.uid, user: user);
      state = AsyncData(
        AuthState.authenticated(user, firebaseUid: identity.uid),
      );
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
      if (!await _isOnline()) {
        throw const AuthApiException(
          code: 'OFFLINE',
          message: "You're offline. Connect to the internet to sign in.",
        );
      }
      final identity = await _firebase.signIn(email: email, password: password);
      if (!identity.emailVerified) {
        state = AsyncData(
          AuthState.awaitingVerification(email: identity.email),
        );
        return LoginOutcome.verificationRequired;
      }
      final user = await _loadCurrentUserWithFreshToken();
      await _offlineCache.saveIdentity(firebaseUid: identity.uid, user: user);
      state = AsyncData(
        AuthState.authenticated(user, firebaseUid: identity.uid),
      );
      return LoginOutcome.authenticated;
    } catch (error, stackTrace) {
      if (_isAuthenticationRejection(error)) {
        await _safeFirebaseSignOut();
      }
      final visibleError = _isNetworkFailure(error)
          ? const AuthApiException(
              code: 'OFFLINE',
              message: "You're offline. Connect to the internet to sign in.",
            )
          : error;
      state = AsyncError(visibleError, stackTrace);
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
    _usingOfflineSession = false;
    await _offlineCache.clear();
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

  Future<AuthState> _loadAndCacheCurrentUser(
    FirebaseAuthIdentity identity,
  ) async {
    final user = await _loadCurrentUserWithFreshToken();
    await _offlineCache.saveIdentity(firebaseUid: identity.uid, user: user);
    _usingOfflineSession = false;
    return AuthState.authenticated(user, firebaseUid: identity.uid);
  }

  Future<AuthState> _restoreOfflineSession(
    FirebaseAuthIdentity identity,
  ) async {
    final cached = await _offlineCache.read();
    final sameFirebaseUser = cached?.firebaseUid == identity.uid;
    final sameEmail =
        cached?.user.email.trim().toLowerCase() ==
        identity.email.trim().toLowerCase();
    if (!sameFirebaseUser || !sameEmail) {
      await _offlineCache.clear();
      return const AuthState.unauthenticated();
    }
    _usingOfflineSession = true;
    return AuthState.authenticated(
      cached!.user,
      firebaseUid: identity.uid,
      isOffline: true,
    );
  }

  Future<void> revalidateOnlineSession() async {
    if (_revalidating || !_usingOfflineSession) return;
    _revalidating = true;
    try {
      final identity = await _firebase.waitForInitialUser();
      if (identity == null || !identity.emailVerified) {
        _usingOfflineSession = false;
        await _offlineCache.clear();
        state = AsyncData(
          identity == null
              ? const AuthState.unauthenticated()
              : AuthState.awaitingVerification(email: identity.email),
        );
        return;
      }
      final cached = await _offlineCache.read();
      if (cached?.firebaseUid != identity.uid) {
        _usingOfflineSession = false;
        await _offlineCache.clear();
        await _safeFirebaseSignOut();
        state = const AsyncData(AuthState.unauthenticated());
        return;
      }
      state = AsyncData(await _loadAndCacheCurrentUser(identity));
    } catch (error) {
      if (_isAuthenticationRejection(error)) {
        _usingOfflineSession = false;
        await _offlineCache.clear();
        await _safeFirebaseSignOut();
        state = const AsyncData(AuthState.unauthenticated());
      }
      // Network failures keep the locally restored shell available. A later
      // connectivity transition or app restart will attempt validation again.
    } finally {
      _revalidating = false;
    }
  }

  Future<bool> _isOnline() async {
    try {
      return await _connectivity.isOnline();
    } catch (_) {
      // If the platform connectivity plugin cannot report a state, preserve
      // normal online authentication and let Firebase/API errors decide.
      return true;
    }
  }

  bool _isNetworkFailure(Object error) =>
      error is AuthApiException &&
      const {
        'NETWORK_ERROR',
        'NETWORK_TIMEOUT',
        'OFFLINE',
      }.contains(error.code);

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
