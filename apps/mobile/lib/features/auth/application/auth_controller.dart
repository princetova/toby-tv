import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../data/auth_api_client.dart';
import '../data/auth_repository.dart';
import '../data/auth_session_store.dart';
import '../domain/auth_models.dart';

final authApiClientProvider = Provider<AuthApiClient>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return AuthApiClient(client: client);
});

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(ref.watch(authApiClientProvider)),
);

final authSessionStoreProvider = Provider<AuthSessionStore>(
  (ref) => SecureAuthSessionStore(),
);

final authControllerProvider = AsyncNotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

class AuthController extends AsyncNotifier<AuthState> {
  late final AuthRepository _repository;
  late final AuthSessionStore _sessionStore;

  @override
  Future<AuthState> build() async {
    _repository = ref.read(authRepositoryProvider);
    _sessionStore = ref.read(authSessionStoreProvider);

    try {
      final refreshToken = await _sessionStore.readRefreshToken();
      if (refreshToken == null) {
        return const AuthState.unauthenticated();
      }
      final session = await _repository.refresh(refreshToken);
      await _sessionStore.save(session);
      return AuthState.authenticated(session.user);
    } catch (_) {
      try {
        await _sessionStore.clear();
      } catch (_) {
        // A platform storage failure must not block an unauthenticated launch.
      }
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
    try {
      final delivery = await _repository.register(
        displayName: displayName,
        email: email,
        password: password,
        marketingOptIn: marketingOptIn,
      );
      state = AsyncData(
        AuthState.awaitingVerification(
          email: delivery.email,
          maskedDestination: delivery.maskedDestination,
        ),
      );
      return true;
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      return false;
    }
  }

  Future<bool> resendVerification(String email) async {
    state = const AsyncLoading();
    try {
      final delivery = await _repository.resendVerification(email);
      state = AsyncData(
        AuthState.awaitingVerification(
          email: delivery.email,
          maskedDestination: delivery.maskedDestination,
        ),
      );
      return true;
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      return false;
    }
  }

  Future<bool> verifyEmail({
    required String email,
    required String code,
  }) async {
    state = const AsyncLoading();
    try {
      final session = await _repository.verifyEmail(email: email, code: code);
      await _sessionStore.save(session);
      state = AsyncData(AuthState.authenticated(session.user));
      return true;
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      return false;
    }
  }

  Future<bool> login({required String email, required String password}) async {
    state = const AsyncLoading();
    try {
      final session = await _repository.login(email: email, password: password);
      await _sessionStore.save(session);
      state = AsyncData(AuthState.authenticated(session.user));
      return true;
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      return false;
    }
  }

  Future<void> signOut() async {
    state = const AsyncLoading();
    String? refreshToken;
    try {
      refreshToken = await _sessionStore.readRefreshToken();
    } catch (_) {
      refreshToken = null;
    }
    if (refreshToken != null) {
      try {
        await _repository.logout(refreshToken);
      } catch (_) {
        // Local credentials are still cleared when the network is unavailable.
      }
    }
    try {
      await _sessionStore.clear();
    } catch (_) {
      // The in-memory state is still cleared when platform storage fails.
    }
    state = const AsyncData(AuthState.unauthenticated());
  }
}
