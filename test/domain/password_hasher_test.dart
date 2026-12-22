import 'package:flutter_test/flutter_test.dart';
import 'package:my_erp/core/security/password_hasher.dart';

void main() {
  test('hashes password with unique random salt and verifies accurately', () {
    final hash1 = PasswordHasher.hashPassword('Sup3rSecret!', iterations: 2000);
    final hash2 = PasswordHasher.hashPassword('Sup3rSecret!', iterations: 2000);

    expect(hash1, isNot(equals(hash2)));
    expect(hash1.startsWith(r'pbkdf2_sha256$2000$'), isTrue);
    expect(PasswordHasher.verifyPassword('Sup3rSecret!', hash1), isTrue);
    expect(PasswordHasher.verifyPassword('WrongPass!', hash1), isFalse);
    expect(PasswordHasher.verifyPassword('Sup3rSecret!', 'corrupted'), isFalse);
  });

  test('validates email and password strength', () {
    expect(PasswordHasher.validateEmail(''), isNotNull);
    expect(PasswordHasher.validateEmail('not-an-email'), isNotNull);
    expect(PasswordHasher.validateEmail('boss@agency.com'), isNull);

    expect(PasswordHasher.validateNewPassword('1234567'), isNotNull);
    expect(PasswordHasher.validateNewPassword('12345678'), isNull);
  });
}
