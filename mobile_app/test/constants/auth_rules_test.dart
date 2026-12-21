import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/constants/auth_rules.dart';

// A syntactically valid email of exactly [length] characters (196 to 259):
// a 64-character local part and DNS labels of at most 63 characters.
String _email(int length) =>
    '${'a' * 64}@${'b' * 63}.${'c' * 63}.${'d' * (length - 196)}.ch';

void main() {
  group('AuthRules.usernameError', () {
    test('accepts 3 and 30 characters, digits, dots and underscores', () {
      for (final username in ['abc', 'a' * 29, 'a' * 30, 'jean.d_2']) {
        expect(AuthRules.usernameError(username), isNull, reason: username);
      }
    });

    test('rejects 2 and 31 characters, spaces, symbols and accents', () {
      for (final username in ['', 'ab', 'a' * 31, 'jean d', 'jean-d', 'josé']) {
        expect(
          AuthRules.usernameError(username),
          startsWith('Username must be 3 to 30 characters'),
          reason: username,
        );
      }
    });

    test('the input formatter drops characters a username may not use', () {
      final formatter = AuthRules.usernameInputFormatters.single;
      final result = formatter.formatEditUpdate(
        TextEditingValue.empty,
        const TextEditingValue(text: 'jean d-2.é_x'),
      );
      expect(result.text, 'jeand2._x');
    });
  });

  group('AuthRules.emailError', () {
    test('accepts a plain address and one of 254 characters', () {
      expect(AuthRules.emailError('camille.b@epfl.ch'), isNull);
      expect(_email(254).length, 254);
      expect(AuthRules.emailError(_email(254)), isNull);
    });

    test('rejects 255 characters and malformed addresses', () {
      for (final email in [
        _email(255),
        'not-an-email',
        'a@b',
        'a b@epfl.ch',
        '@epfl.ch',
      ]) {
        expect(
          AuthRules.emailError(email),
          'Enter a valid email address.',
          reason: email,
        );
      }
    });
  });

  test('the email input formatter drops whitespace', () {
    final formatter = AuthRules.emailInputFormatters.single;
    final result = formatter.formatEditUpdate(
      TextEditingValue.empty,
      const TextEditingValue(text: ' camille.b@epfl.ch\t '),
    );
    expect(result.text, 'camille.b@epfl.ch');
  });

  test('backendLength counts like the backend', () {
    expect(AuthRules.backendLength('password'), 8);
    expect(AuthRules.backendLength('\u{1F600}'), 1); // emoji: 2 code units
    expect(AuthRules.backendLength('\u2764\uFE0F'), 1); // heart + selector
    expect(AuthRules.backendLength('\u00E9'), 1);
    // Values from validator.js 13.15.35 isLength on the same strings.
    expect(AuthRules.backendLength('a\uFE0F\uFE0F'), 2);
    expect(AuthRules.backendLength('\uFE0Fa'), 2);
    expect(AuthRules.backendLength('\u{1F600}\uFE0F'), 1);
    expect(AuthRules.backendLength('abcdefgh${'\uFE0F' * 122}'), 129);
  });

  test('a password padded with selectors is rejected like the backend', () {
    expect(
      AuthRules.newPasswordError('abcdefgh${'\uFE0F' * 122}'),
      'Password must be at most 128 characters.',
    );
    expect(AuthRules.newPasswordError('abcdefgh${'\uFE0F' * 121}'), isNull);
  });

  group('AuthRules.newPasswordError', () {
    test('accepts 8 and 128 characters, including spaces', () {
      for (final password in ['12345678', ' padded ', 'p' * 128]) {
        expect(AuthRules.newPasswordError(password), isNull);
      }
    });

    test('counts an emoji once, like the backend', () {
      const emoji = '\u{1F600}';
      expect(AuthRules.newPasswordError(emoji * 128), isNull);
      expect(
        AuthRules.newPasswordError(emoji * 129),
        'Password must be at most 128 characters.',
      );
      expect(
        AuthRules.newPasswordError(emoji * 4),
        'Password must be at least 8 characters.',
      );
    });

    test('rejects 7 and 129 characters', () {
      expect(
        AuthRules.newPasswordError('1234567'),
        'Password must be at least 8 characters.',
      );
      expect(
        AuthRules.newPasswordError('p' * 129),
        'Password must be at most 128 characters.',
      );
    });
  });
}
