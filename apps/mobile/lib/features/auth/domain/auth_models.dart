enum AuthStatus {
  unauthenticated,
  awaitingVerification,
  accountSetupRequired,
  reconnecting,
  authenticated,
}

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
  const AuthState._({
    required this.status,
    this.user,
    this.pendingEmail,
    this.firebaseUid,
    this.isOffline = false,
    this.reconnectMessage,
  });

  const AuthState.unauthenticated()
    : this._(status: AuthStatus.unauthenticated);

  const AuthState.awaitingVerification({required String email})
    : this._(status: AuthStatus.awaitingVerification, pendingEmail: email);

  const AuthState.accountSetupRequired({
    required String email,
    required String firebaseUid,
  }) : this._(
         status: AuthStatus.accountSetupRequired,
         pendingEmail: email,
         firebaseUid: firebaseUid,
       );

  const AuthState.reconnecting({
    required String email,
    required String firebaseUid,
    required String message,
  }) : this._(
         status: AuthStatus.reconnecting,
         pendingEmail: email,
         firebaseUid: firebaseUid,
         reconnectMessage: message,
       );

  const AuthState.authenticated(
    AuthUser user, {
    String? firebaseUid,
    bool isOffline = false,
  }) : this._(
         status: AuthStatus.authenticated,
         user: user,
         firebaseUid: firebaseUid,
         isOffline: isOffline,
       );

  final AuthStatus status;
  final AuthUser? user;
  final String? pendingEmail;
  final String? firebaseUid;
  final bool isOffline;
  final String? reconnectMessage;

  bool get isAuthenticated => status == AuthStatus.authenticated;
  bool get requiresAccountSetup => status == AuthStatus.accountSetupRequired;
  bool get isReconnecting => status == AuthStatus.reconnecting;
}

class AuthApiException implements Exception {
  const AuthApiException({
    required this.code,
    required this.message,
    this.details = const [],
    this.statusCode,
  });

  final String code;
  final String message;
  final List<dynamic> details;
  final int? statusCode;

  @override
  String toString() => message;
}
