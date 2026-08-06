import 'package:unorm_dart/unorm_dart.dart' as unorm;

abstract final class AuthPassword {
  static String normalizeNfc(String value) => unorm.nfc(value);

  static int codePointLength(String value) => normalizeNfc(value).runes.length;
}
