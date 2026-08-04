abstract interface class PasswordRecoveryService {
  Future<void> requestCode(String email);

  Future<void> verifyCode({required String email, required String code});

  Future<void> resendCode(String email);

  Future<void> resetPassword({
    required String email,
    required String code,
    required String password,
  });
}

class PasswordRecoveryPresentationException implements Exception {
  const PasswordRecoveryPresentationException(this.message);

  final String message;

  @override
  String toString() => message;
}
