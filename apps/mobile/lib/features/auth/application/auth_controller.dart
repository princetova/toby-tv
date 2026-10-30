import 'dart:async';
import 'dart:developer' as developer;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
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

enum LoginOutcome {
  authenticated,
  verificationRequired,
  accountSetupRequired,
  reconnecting,
  superseded,
  failed,
}

class AuthController extends AsyncNotifier<AuthState> {
  late final AuthRepository _repository;
  late final FirebaseAuthGateway _firebase;
  late final OfflineSessionCache _offlineCache;
  late final ConnectivityStatusGateway _connectivity;
  var _usingOfflineSession = false;
  var _revalidating = false;
  var _signInGeneration = 0;
  var _signInContextGeneration = 0;
  int? _activeSignInContext;
  String? _activeSignInEmail;
  Object? _signInError;
  Future<void> _signInQueue = Future<void>.value();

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
        return await _restoreOrReconnect(identity);
      }
      try {
        return await _loadAndCacheCurrentUser(identity);
      } catch (error) {
        if (_isAuthenticationRejection(error)) {
          await _offlineCache.clear();
          await _safeFirebaseSignOut();
          return const AuthState.unauthenticated();
        }
        if (error is AuthApiException && error.code == 'PROFILE_NOT_FOUND') {
          return AuthState.accountSetupRequired(
            email: identity.email.trim().toLowerCase(),
            firebaseUid: identity.uid,
          );
        }
        return _restoreOrReconnect(identity, error: error);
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
    _invalidateSignInPresentation();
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
      final user = await _loadCurrentUserWithTokenRefresh();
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
    int? contextId,
  }) async {
    final normalizedEmail = _normalizeEmail(email);
    final effectiveContext = contextId ?? beginSignInContext(normalizedEmail);
    if (!_ownsSignInContext(effectiveContext, normalizedEmail)) {
      return LoginOutcome.superseded;
    }
    final generation = ++_signInGeneration;
    _signInError = null;
    state = const AsyncLoading();
    final result = _signInQueue.then(
      (_) => _performLogin(
        email: email,
        normalizedEmail: normalizedEmail,
        password: password,
        contextId: effectiveContext,
        generation: generation,
      ),
    );
    _signInQueue = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  Future<LoginOutcome> _performLogin({
    required String email,
    required String normalizedEmail,
    required String password,
    required int contextId,
    required int generation,
  }) async {
    FirebaseAuthIdentity? identity;
    var phase = 'password_submit';
    final totalTimer = Stopwatch()..start();
    Stopwatch? tokenTimer;
    Stopwatch? apiTimer;
    try {
      _authLog('password submit started');
      if (!_isCurrentSignIn(contextId, normalizedEmail, generation)) {
        return LoginOutcome.superseded;
      }
      phase = 'connectivity_check';
      if (!await _isOnline()) {
        throw const AuthApiException(
          code: 'OFFLINE',
          message: "You're offline. Connect to the internet to sign in.",
        );
      }
      if (!_isCurrentSignIn(contextId, normalizedEmail, generation)) {
        return LoginOutcome.superseded;
      }
      phase = 'firebase_sign_in';
      _authLog('firebase sign-in started');
      final firebaseTimer = Stopwatch()..start();
      identity = await _firebase.signIn(email: email, password: password);
      firebaseTimer.stop();
      _authLog('firebase sign-in success');
      _authTimingLog('firebase sign-in', firebaseTimer.elapsed);
      if (!_isCurrentSignIn(contextId, normalizedEmail, generation)) {
        await _safeFirebaseSignOut();
        return LoginOutcome.superseded;
      }
      if (!identity.emailVerified) {
        state = AsyncData(
          AuthState.awaitingVerification(email: identity.email),
        );
        return LoginOutcome.verificationRequired;
      }
      phase = 'firebase_token';
      final user = await _loadCurrentUserWithTokenRefresh(
        forceRefresh: true,
        onTokenRequestStarted: () {
          phase = 'firebase_token';
          tokenTimer = Stopwatch()..start();
          _authLog('firebase token request started');
        },
        onTokenAcquired: () {
          tokenTimer?.stop();
          _authLog('firebase token acquired');
          _authTimingLog('firebase token', tokenTimer?.elapsed);
        },
        onApiBootstrapStarted: () {
          phase = 'api_bootstrap';
          apiTimer = Stopwatch()..start();
          _authLog('api bootstrap started');
        },
        onApiBootstrapStatus: (status) {
          apiTimer?.stop();
          _authLog('api bootstrap status=$status');
          _authTimingLog('/auth/me', apiTimer?.elapsed, statusCode: status);
        },
      );
      if (!_isCurrentSignIn(contextId, normalizedEmail, generation)) {
        await _safeFirebaseSignOut();
        return LoginOutcome.superseded;
      }
      phase = 'session_cache';
      final cacheTimer = Stopwatch()..start();
      await _offlineCache.saveIdentity(firebaseUid: identity.uid, user: user);
      cacheTimer.stop();
      _authTimingLog('offline session cache', cacheTimer.elapsed);
      if (!_isCurrentSignIn(contextId, normalizedEmail, generation)) {
        await _offlineCache.clear();
        await _safeFirebaseSignOut();
        return LoginOutcome.superseded;
      }
      _signInError = null;
      state = AsyncData(
        AuthState.authenticated(user, firebaseUid: identity.uid),
      );
      _authLog('navigation ready');
      totalTimer.stop();
      _authTimingLog('navigation ready total', totalTimer.elapsed);
      return LoginOutcome.authenticated;
    } catch (error, stackTrace) {
      totalTimer.stop();
      _authTimingLog('failed total', totalTimer.elapsed);
      _authLog('failure phase=$phase; type=${_classifyAuthFailure(error)}');
      if (!_isCurrentSignIn(contextId, normalizedEmail, generation)) {
        if (identity != null) await _safeFirebaseSignOut();
        return LoginOutcome.superseded;
      }
      if (identity != null &&
          identity.emailVerified &&
          error is AuthApiException &&
          error.code == 'PROFILE_NOT_FOUND') {
        _signInError = null;
        state = AsyncData(
          AuthState.accountSetupRequired(
            email: identity.email.trim().toLowerCase(),
            firebaseUid: identity.uid,
          ),
        );
        return LoginOutcome.accountSetupRequired;
      }
      if (_isAuthenticationRejection(error)) {
        await _safeFirebaseSignOut();
      } else if (identity != null && identity.emailVerified) {
        _signInError = null;
        state = AsyncData(_reconnectingState(identity, error));
        return LoginOutcome.reconnecting;
      }
      final visibleError = _visibleLoginError(error);
      _signInError = visibleError;
      state = AsyncError(visibleError, stackTrace);
      return LoginOutcome.failed;
    }
  }

  int beginSignInContext(String email) {
    final contextId = ++_signInContextGeneration;
    _activeSignInContext = contextId;
    _activeSignInEmail = _normalizeEmail(email);
    _signInError = null;
    _signInGeneration++;
    return contextId;
  }

  void activateSignInContext(int contextId, String email) {
    if (!_ownsSignInContext(contextId, _normalizeEmail(email))) return;
    final current = switch (state) {
      AsyncData(:final value) => value,
      _ => null,
    };
    if (state.isLoading ||
        state.hasError ||
        current?.requiresAccountSetup == true) {
      state = const AsyncData(AuthState.unauthenticated());
    }
  }

  void cancelSignInContext(int contextId) {
    if (_activeSignInContext != contextId) return;
    _signInGeneration++;
    _activeSignInContext = null;
    _activeSignInEmail = null;
    _signInError = null;
    final contextGeneration = _signInContextGeneration;
    Future<void>.microtask(() {
      if (ref.mounted &&
          _activeSignInContext == null &&
          _signInContextGeneration == contextGeneration &&
          (state.isLoading || state.hasError)) {
        state = const AsyncData(AuthState.unauthenticated());
      }
    });
  }

  Object? signInErrorFor(String email, int contextId) {
    return _ownsSignInContext(contextId, _normalizeEmail(email))
        ? _signInError
        : null;
  }

  void clearCredentialSignInError(int contextId) {
    if (_activeSignInContext != contextId ||
        !_isCredentialError(_signInError)) {
      return;
    }
    _signInError = null;
    if (state.hasError) {
      state = const AsyncData(AuthState.unauthenticated());
    }
  }

  Future<bool> completeAccountSetup({
    required String displayName,
    required bool marketingOptIn,
  }) async {
    final setup = switch (state) {
      AsyncData(:final value) when value.requiresAccountSetup => value,
      _ => null,
    };
    if (setup == null) return false;
    final generation = ++_signInGeneration;
    state = const AsyncLoading();
    try {
      final identity = await _firebase.reloadCurrentUser();
      if (identity == null ||
          !identity.emailVerified ||
          identity.uid != setup.firebaseUid ||
          _normalizeEmail(identity.email) !=
              _normalizeEmail(setup.pendingEmail ?? '')) {
        throw const AuthApiException(
          code: 'ACCOUNT_SETUP_SESSION_INVALID',
          message: 'Sign in again to complete account setup.',
        );
      }
      final user = await _syncProfileWithTokenRefresh(
        displayName: displayName,
        marketingOptIn: marketingOptIn,
      );
      if (generation != _signInGeneration) return false;
      await _offlineCache.saveIdentity(firebaseUid: identity.uid, user: user);
      if (generation != _signInGeneration) return false;
      _invalidateSignInPresentation();
      state = AsyncData(
        AuthState.authenticated(user, firebaseUid: identity.uid),
      );
      return true;
    } catch (error, stackTrace) {
      if (generation == _signInGeneration) {
        state = AsyncError(error, stackTrace);
      }
      return false;
    }
  }

  Future<void> abandonAccountSetup() async {
    _invalidateSignInPresentation();
    await _safeFirebaseSignOut();
    state = const AsyncData(AuthState.unauthenticated());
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
    _invalidateSignInPresentation();
    state = const AsyncLoading();
    _usingOfflineSession = false;
    await _offlineCache.clear();
    await _safeFirebaseSignOut();
    state = const AsyncData(AuthState.unauthenticated());
  }

  Future<void> retryBackendBootstrap() async {
    final reconnecting = switch (state) {
      AsyncData(:final value) when value.isReconnecting => value,
      _ => null,
    };
    if (reconnecting == null) return;
    state = const AsyncLoading();
    try {
      final identity = await _firebase.waitForInitialUser();
      if (identity == null) {
        await _offlineCache.clear();
        state = const AsyncData(AuthState.unauthenticated());
        return;
      }
      if (!identity.emailVerified) {
        state = AsyncData(
          AuthState.awaitingVerification(email: identity.email),
        );
        return;
      }
      final ready = await _loadAndCacheCurrentUser(identity);
      state = AsyncData(ready);
    } catch (error) {
      if (_isAuthenticationRejection(error)) {
        await _offlineCache.clear();
        await _safeFirebaseSignOut();
        state = const AsyncData(AuthState.unauthenticated());
        return;
      }
      final identity = await _firebase.waitForInitialUser();
      if (identity == null) {
        await _offlineCache.clear();
        state = const AsyncData(AuthState.unauthenticated());
        return;
      }
      state = AsyncData(_reconnectingState(identity, error));
    }
  }

  Future<void> deleteAccount({
    Future<void> Function()? clearLocalAccountData,
  }) async {
    final current = state.value;
    if (current == null || !current.isAuthenticated || current.isOffline) {
      throw const AuthApiException(
        code: 'ACCOUNT_DELETION_REQUIRES_ONLINE_AUTH',
        message:
            'Connect to the internet and sign in again to delete your account.',
      );
    }
    final token = await _firebase.getIdToken(forceRefresh: true);
    await _repository.deleteAccount(token);

    try {
      await clearLocalAccountData?.call();
    } catch (_) {
      // The server-side account and Firebase identity are already deleted.
      // Owner-scoped local records become inaccessible after sign-out; a later
      // storage cleanup can remove any file the platform could not delete now.
    }
    _invalidateSignInPresentation();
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

  Future<AuthUser> _loadCurrentUserWithTokenRefresh({
    bool forceRefresh = false,
    void Function()? onTokenRequestStarted,
    void Function()? onTokenAcquired,
    void Function()? onApiBootstrapStarted,
    void Function(int statusCode)? onApiBootstrapStatus,
  }) async {
    onTokenRequestStarted?.call();
    final token = await _firebase.getIdToken(forceRefresh: forceRefresh);
    onTokenAcquired?.call();
    try {
      onApiBootstrapStarted?.call();
      return await _repository.getCurrentUser(
        token,
        onResponseStatus: onApiBootstrapStatus,
      );
    } on AuthApiException catch (error) {
      if (error.statusCode != 401) {
        rethrow;
      }
      onTokenRequestStarted?.call();
      final refreshedToken = await _firebase.getIdToken(forceRefresh: true);
      onTokenAcquired?.call();
      onApiBootstrapStarted?.call();
      return _repository.getCurrentUser(
        refreshedToken,
        onResponseStatus: onApiBootstrapStatus,
      );
    }
  }

  Future<AuthUser> _syncProfileWithTokenRefresh({
    required String displayName,
    required bool marketingOptIn,
  }) async {
    final token = await _firebase.getIdToken();
    try {
      return await _repository.syncProfile(
        idToken: token,
        displayName: displayName,
        marketingOptIn: marketingOptIn,
      );
    } on AuthApiException catch (error) {
      if (error.statusCode != 401) rethrow;
      final refreshedToken = await _firebase.getIdToken(forceRefresh: true);
      return _repository.syncProfile(
        idToken: refreshedToken,
        displayName: displayName,
        marketingOptIn: marketingOptIn,
      );
    }
  }

  Future<AuthState> _loadAndCacheCurrentUser(
    FirebaseAuthIdentity identity,
  ) async {
    final user = await _loadCurrentUserWithTokenRefresh();
    await _offlineCache.saveIdentity(firebaseUid: identity.uid, user: user);
    _usingOfflineSession = false;
    return AuthState.authenticated(user, firebaseUid: identity.uid);
  }

  Future<AuthState> _restoreOrReconnect(
    FirebaseAuthIdentity identity, {
    Object? error,
  }) async {
    final restored = await _restoreOfflineSession(identity);
    return restored ?? _reconnectingState(identity, error);
  }

  Future<AuthState?> _restoreOfflineSession(
    FirebaseAuthIdentity identity,
  ) async {
    final cached = await _offlineCache.read();
    final sameFirebaseUser = cached?.firebaseUid == identity.uid;
    final sameEmail =
        cached?.user.email.trim().toLowerCase() ==
        identity.email.trim().toLowerCase();
    if (!sameFirebaseUser || !sameEmail) {
      await _offlineCache.clear();
      return null;
    }
    _usingOfflineSession = true;
    return AuthState.authenticated(
      cached!.user,
      firebaseUid: identity.uid,
      isOffline: true,
    );
  }

  AuthState _reconnectingState(FirebaseAuthIdentity identity, [Object? error]) {
    final message = _isNetworkFailure(error ?? const Object())
        ? 'TOBY TV is taking longer than usual to respond.'
        : 'TOBY TV could not finish connecting your account.';
    return AuthState.reconnecting(
      email: identity.email.trim().toLowerCase(),
      firebaseUid: identity.uid,
      message: message,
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
        'NETWORK_CONNECTION',
        'NETWORK_TIMEOUT',
        'OFFLINE',
      }.contains(error.code);

  Object _visibleLoginError(Object error) {
    if (error is! AuthApiException) return error;
    return switch (error.code) {
      'OFFLINE' => error,
      'NETWORK_TIMEOUT' => const AuthApiException(
        code: 'SERVICE_TIMEOUT',
        message: 'TOBY TV is taking too long to respond. Try again shortly.',
      ),
      'NETWORK_ERROR' || 'NETWORK_CONNECTION' => const AuthApiException(
        code: 'SERVICE_UNAVAILABLE',
        message: 'TOBY TV could not be reached. Try again shortly.',
      ),
      _ => error,
    };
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

  bool _ownsSignInContext(int contextId, String email) =>
      _activeSignInContext == contextId && _activeSignInEmail == email;

  bool _isCurrentSignIn(int contextId, String email, int generation) =>
      _ownsSignInContext(contextId, email) && _signInGeneration == generation;

  bool _isCredentialError(Object? error) =>
      error is AuthApiException && error.code == 'INVALID_CREDENTIALS';

  String _classifyAuthFailure(Object error) {
    if (error is TimeoutException) return 'timeout';
    if (error is! AuthApiException) return 'unexpected';
    if (error.code == 'NETWORK_TIMEOUT') return 'timeout';
    if (error.code == 'NETWORK_CONNECTION' || error.code == 'NETWORK_ERROR') {
      return 'connection_failure';
    }
    if (error.code == 'INVALID_RESPONSE') return 'malformed_json';
    return switch (error.statusCode) {
      401 => 'unauthorized',
      403 => 'forbidden',
      429 => 'rate_limited',
      final status? when status >= 500 => 'server_error',
      _ => 'api_${error.code.toLowerCase()}',
    };
  }

  void _authLog(String message) {
    developer.log(message, name: 'TOBY TV auth');
  }

  void _authTimingLog(String operation, Duration? elapsed, {int? statusCode}) {
    if (!kDebugMode || elapsed == null) return;
    final status = statusCode == null ? '' : '; status=$statusCode';
    developer.log(
      'timing operation=$operation; durationMs=${elapsed.inMilliseconds}$status',
      name: 'TOBY TV auth',
    );
  }

  String _normalizeEmail(String email) => email.trim().toLowerCase();

  void _invalidateSignInPresentation() {
    _signInGeneration++;
    _activeSignInContext = null;
    _activeSignInEmail = null;
    _signInError = null;
  }
}
