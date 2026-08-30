import 'package:firebase_auth/firebase_auth.dart';

import '../domain/auth_models.dart';
import '../domain/auth_password.dart';

class FirebaseAuthIdentity {
  const FirebaseAuthIdentity({
    required this.uid,
    required this.email,
    required this.emailVerified,
    this.displayName,
  });

  final String uid;
  final String email;
  final bool emailVerified;
  final String? displayName;
}

abstract interface class FirebaseAuthGateway {
  Future<FirebaseAuthIdentity?> waitForInitialUser();
  Future<FirebaseAuthIdentity> register({
    required String email,
    required String password,
    required String displayName,
  });
  Future<FirebaseAuthIdentity> signIn({
    required String email,
    required String password,
  });
  Future<FirebaseAuthIdentity?> reloadCurrentUser();
  Future<void> resendVerificationEmail();
  Future<void> sendPasswordResetEmail(String email);
  Future<String> getIdToken({bool forceRefresh = false});
  Future<void> deleteCurrentUser();
  Future<void> signOut();
}

class DefaultFirebaseAuthGateway implements FirebaseAuthGateway {
  DefaultFirebaseAuthGateway(this._auth);

  final FirebaseAuth _auth;

  @override
  Future<FirebaseAuthIdentity?> waitForInitialUser() async {
    final user = await _auth.authStateChanges().first;
    return user == null ? null : _identity(user);
  }

  @override
  Future<FirebaseAuthIdentity> register({
    required String email,
    required String password,
    required String displayName,
  }) async {
    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email.trim().toLowerCase(),
        password: AuthPassword.normalizeNfc(password),
      );
      final user = credential.user!;
      await user.updateDisplayName(displayName.trim());
      await user.reload();
      return _identity(_auth.currentUser!);
    } on FirebaseAuthException catch (error) {
      throw _friendlyFirebaseError(error);
    }
  }

  @override
  Future<FirebaseAuthIdentity> signIn({
    required String email,
    required String password,
  }) async {
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email.trim().toLowerCase(),
        password: AuthPassword.normalizeNfc(password),
      );
      return _identity(credential.user!);
    } on FirebaseAuthException catch (error) {
      throw _friendlyFirebaseError(error);
    }
  }

  @override
  Future<FirebaseAuthIdentity?> reloadCurrentUser() async {
    final current = _auth.currentUser;
    if (current == null) {
      return null;
    }
    try {
      await current.reload();
      return _identity(_auth.currentUser!);
    } on FirebaseAuthException catch (error) {
      throw _friendlyFirebaseError(error);
    }
  }

  @override
  Future<void> resendVerificationEmail() async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const AuthApiException(
        code: 'NO_PENDING_USER',
        message: 'Start registration or sign in again.',
      );
    }
    try {
      await user.sendEmailVerification();
    } on FirebaseAuthException catch (error) {
      throw _friendlyFirebaseError(error);
    }
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim().toLowerCase());
    } on FirebaseAuthException catch (error) {
      throw _friendlyFirebaseError(error);
    }
  }

  @override
  Future<String> getIdToken({bool forceRefresh = false}) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const AuthApiException(
        code: 'UNAUTHENTICATED',
        message: 'Sign in to continue.',
      );
    }
    try {
      final token = await user.getIdToken(forceRefresh);
      if (token == null || token.isEmpty) {
        throw const AuthApiException(
          code: 'TOKEN_UNAVAILABLE',
          message: 'Your session could not be verified. Sign in again.',
        );
      }
      return token;
    } on FirebaseAuthException catch (error) {
      throw _friendlyFirebaseError(error);
    }
  }

  @override
  Future<void> deleteCurrentUser() async {
    final user = _auth.currentUser;
    if (user != null) {
      await user.delete();
    }
  }

  @override
  Future<void> signOut() => _auth.signOut();

  FirebaseAuthIdentity _identity(User user) {
    final email = user.email;
    if (email == null || email.isEmpty) {
      throw const AuthApiException(
        code: 'EMAIL_REQUIRED',
        message: 'This Firebase account does not have an email address.',
      );
    }
    return FirebaseAuthIdentity(
      uid: user.uid,
      email: email,
      emailVerified: user.emailVerified,
      displayName: user.displayName,
    );
  }
}

AuthApiException _friendlyFirebaseError(FirebaseAuthException error) {
  return switch (error.code) {
    'email-already-in-use' => const AuthApiException(
      code: 'EMAIL_ALREADY_IN_USE',
      message: 'An account already exists for this email address.',
    ),
    'invalid-credential' ||
    'wrong-password' ||
    'user-not-found' => const AuthApiException(
      code: 'INVALID_CREDENTIALS',
      message: 'The email or password is incorrect.',
    ),
    'too-many-requests' => const AuthApiException(
      code: 'TOO_MANY_REQUESTS',
      message: 'Too many attempts. Wait a moment and try again.',
    ),
    'network-request-failed' => const AuthApiException(
      code: 'NETWORK_ERROR',
      message: 'Unable to reach Firebase. Check your connection and try again.',
    ),
    _ => AuthApiException(
      code: error.code.toUpperCase().replaceAll('-', '_'),
      message: 'The authentication request could not be completed.',
    ),
  };
}
