enum AuthStatus { unauthenticated, awaitingVerification, authenticated }

class AuthUser {
  const AuthUser({
    required this.id,
    required this.displayName,
    required this.email,
  });

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    return AuthUser(
      id: json['id'] as String,
      displayName: json['displayName'] as String,
      email: json['email'] as String,
    );
  }

  final String id;
  final String displayName;
  final String email;
}

class AuthState {
  const AuthState._({required this.status, this.user, this.pendingEmail});

  const AuthState.unauthenticated()
    : this._(status: AuthStatus.unauthenticated);

  const AuthState.awaitingVerification({required String email})
    : this._(status: AuthStatus.awaitingVerification, pendingEmail: email);

  const AuthState.authenticated(AuthUser user)
    : this._(status: AuthStatus.authenticated, user: user);

  final AuthStatus status;
  final AuthUser? user;
  final String? pendingEmail;

  bool get isAuthenticated => status == AuthStatus.authenticated;
}

class AuthApiException implements Exception {
  const AuthApiException({
    required this.code,
    required this.message,
    this.details = const [],
  });

  final String code;
  final String message;
  final List<dynamic> details;

  @override
  String toString() => message;
}
