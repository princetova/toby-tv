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

class AuthSession {
  const AuthSession({
    required this.user,
    required this.accessToken,
    required this.refreshToken,
    required this.accessTokenExpiresInSeconds,
    required this.refreshTokenExpiresAt,
  });

  factory AuthSession.fromJson(Map<String, dynamic> json) {
    final session = json['session'] as Map<String, dynamic>;
    return AuthSession(
      user: AuthUser.fromJson(json['user'] as Map<String, dynamic>),
      accessToken: session['accessToken'] as String,
      refreshToken: session['refreshToken'] as String,
      accessTokenExpiresInSeconds:
          session['accessTokenExpiresInSeconds'] as int,
      refreshTokenExpiresAt: DateTime.parse(
        session['refreshTokenExpiresAt'] as String,
      ),
    );
  }

  final AuthUser user;
  final String accessToken;
  final String refreshToken;
  final int accessTokenExpiresInSeconds;
  final DateTime refreshTokenExpiresAt;
}

class VerificationDelivery {
  const VerificationDelivery({
    required this.email,
    required this.maskedDestination,
    required this.expiresInSeconds,
  });

  factory VerificationDelivery.fromJson(Map<String, dynamic> json) {
    final delivery = json['delivery'] as Map<String, dynamic>;
    return VerificationDelivery(
      email: json['email'] as String,
      maskedDestination: delivery['destination'] as String,
      expiresInSeconds: json['expiresInSeconds'] as int,
    );
  }

  final String email;
  final String maskedDestination;
  final int expiresInSeconds;
}

class AuthState {
  const AuthState._({
    required this.status,
    this.user,
    this.pendingEmail,
    this.maskedDestination,
  });

  const AuthState.unauthenticated()
    : this._(status: AuthStatus.unauthenticated);

  const AuthState.awaitingVerification({
    required String email,
    required String maskedDestination,
  }) : this._(
         status: AuthStatus.awaitingVerification,
         pendingEmail: email,
         maskedDestination: maskedDestination,
       );

  const AuthState.authenticated(AuthUser user)
    : this._(status: AuthStatus.authenticated, user: user);

  final AuthStatus status;
  final AuthUser? user;
  final String? pendingEmail;
  final String? maskedDestination;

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
