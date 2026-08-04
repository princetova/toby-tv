import '../domain/auth_password.dart';

abstract final class AuthValidators {
  static final _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  static String? displayName(String? value) {
    final normalized = value?.trim() ?? '';
    if (normalized.isEmpty) {
      return 'Enter your display name.';
    }
    if (normalized.runes.length > 80) {
      return 'Use 80 characters or fewer.';
    }
    return null;
  }

  static String? firstName(String? value) => _name(value, 'first name');

  static String? lastName(String? value) => _name(value, 'last name');

  static String? _name(String? value, String label) {
    final normalized = value?.trim() ?? '';
    if (normalized.isEmpty) {
      return 'Enter your $label.';
    }
    if (normalized.runes.length > 80) {
      return 'Use 80 characters or fewer.';
    }
    return null;
  }

  static String? birthday(DateTime? value, {DateTime? today}) {
    if (value == null) {
      return 'Choose your birthday.';
    }
    final current = today ?? DateTime.now();
    final currentDate = DateTime(current.year, current.month, current.day);
    final selectedDate = DateTime(value.year, value.month, value.day);
    if (selectedDate.isAfter(currentDate)) {
      return 'Birthday cannot be in the future.';
    }
    return null;
  }

  static String? email(String? value) {
    final normalized = value?.trim() ?? '';
    if (normalized.isEmpty) {
      return 'Enter your email address.';
    }
    if (normalized.length > 254 || !_emailPattern.hasMatch(normalized)) {
      return 'Enter a valid email address.';
    }
    return null;
  }

  static String? password(String? value) {
    final length = AuthPassword.codePointLength(value ?? '');
    if (length < 15) {
      return 'Use at least 15 characters.';
    }
    if (length > 128) {
      return 'Use 128 characters or fewer.';
    }
    return null;
  }

  static String? verificationCode(String? value) {
    if (!RegExp(r'^\d{6}$').hasMatch(value ?? '')) {
      return 'Enter the six-digit code.';
    }
    return null;
  }
}
