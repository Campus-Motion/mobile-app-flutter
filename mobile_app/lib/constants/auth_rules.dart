import 'package:flutter/services.dart';

/// Credential limits shared by sign-in, sign-up and Change Password.
///
/// They match the backend DTOs (`api_v1/src/auth/dto/register.dto.ts`), so
/// the app only sends input the API accepts.
abstract final class AuthRules {
  static const int usernameMinLength = 3;
  static const int usernameMaxLength = 30;
  static const int emailMaxLength = 254;
  static const int passwordMinLength = 8;
  static const int passwordMaxLength = 128;

  static final RegExp _usernamePattern = RegExp(
    '^[A-Za-z0-9._]{$usernameMinLength,$usernameMaxLength}\$',
  );
  static final RegExp _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  /// Blocks characters a username may not contain as they are typed.
  static final List<TextInputFormatter> usernameInputFormatters = [
    FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9._]')),
  ];

  /// Blocks whitespace, which an email cannot contain, before the length cap
  /// applies, so a pasted address with a stray space is not cut short.
  static final List<TextInputFormatter> emailInputFormatters = [
    FilteringTextInputFormatter.deny(RegExp(r'\s')),
  ];

  /// Length as the backend counts it, ported from validator.js `isLength`
  /// (13.15.35): UTF-16 length, minus one per surrogate pair (an emoji counts
  /// once) and one per variation selector (U+FE0E, U+FE0F) that directly
  /// follows a character that is not itself a selector. A selector after
  /// another selector still counts, as on the server.
  static int backendLength(String value) =>
      value.length -
      _presentationSequence.allMatches(value).length -
      _surrogatePair.allMatches(value).length;

  static final RegExp _presentationSequence = RegExp(
    r'[^\uFE0F\uFE0E][\uFE0F\uFE0E]',
  );
  static final RegExp _surrogatePair = RegExp(
    r'[\uD800-\uDBFF][\uDC00-\uDFFF]',
  );

  /// The sign-up username rule, or null when [username] follows it.
  static String? usernameError(String username) =>
      _usernamePattern.hasMatch(username)
      ? null
      : 'Username must be $usernameMinLength to $usernameMaxLength '
            "characters and use only letters, digits, '.' and '_'.";

  /// The sign-up email rule, or null when [email] (already trimmed) follows it.
  static String? emailError(String email) =>
      backendLength(email) <= emailMaxLength && _emailPattern.hasMatch(email)
      ? null
      : 'Enter a valid email address.';

  /// The rule for a new password, or null when [password] follows it.
  /// Passwords are never trimmed.
  static String? newPasswordError(String password) {
    final length = backendLength(password);
    if (length < passwordMinLength) {
      return 'Password must be at least $passwordMinLength characters.';
    }
    if (length > passwordMaxLength) {
      return 'Password must be at most $passwordMaxLength characters.';
    }
    return null;
  }
}
