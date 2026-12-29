import 'package:flutter_test/flutter_test.dart';
import 'package:main/utils/password_validation.dart';

void main() {
  group('password validation', () {
    test('accepts exactly 8 characters', () {
      expect(validatePassword('abcdefgh'), isNull);
    });

    test('accepts passwords longer than 8 characters', () {
      expect(validatePassword('password'), isNull);
      expect(validatePassword('without uppercase or digit'), isNull);
    });

    test('rejects passwords shorter than 8 characters', () {
      expect(validatePassword('1234567'), isNotNull);
    });

    test('does not require uppercase letters or digits', () {
      expect(validatePassword('abcdefgh'), isNull);
      expect(validatePassword('abcdefgh!'), isNull);
    });

    test('rejects confirmation mismatch', () {
      expect(
        validatePasswordConfirmation('abcdefgh', 'abcdefgi'),
        'Passwords do not match',
      );
      expect(validatePasswordConfirmation('abcdefgh', 'abcdefgh'), isNull);
    });
  });
}
