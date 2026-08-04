import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/features/auth/domain/auth_password.dart';
import 'package:toby_tv/features/auth/presentation/auth_validators.dart';

void main() {
  test('canonical password forms normalize to the same NFC value', () {
    const decomposed = 'a memorable cafe\u0301 passphrase';
    const composed = 'a memorable café passphrase';

    expect(AuthPassword.normalizeNfc(decomposed), composed);
    expect(AuthPassword.normalizeNfc(composed), composed);
  });

  test('registration validation counts normalized Unicode code points', () {
    expect(AuthValidators.password(_repeat('e\u0301', 8)), isNotNull);
    expect(AuthValidators.password(_repeat('e\u0301', 15)), isNull);
  });

  test('password normalization does not trim spaces', () {
    final spaces = _repeat(' ', 15);

    expect(AuthPassword.normalizeNfc(spaces), spaces);
    expect(AuthValidators.password(spaces), isNull);
  });
}

String _repeat(String value, int count) => List.filled(count, value).join();
