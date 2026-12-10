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

  /// The sign-up username rule, or null when [username] follows it.
  static String? usernameError(String username) =>
      _usernamePattern.hasMatch(username)
      ? null
      : 'Username must be $usernameMinLength to $usernameMaxLength '
            "characters and use only letters, digits, '.' and '_'.";

  /// The sign-up email rule, or null when [email] (already trimmed) follows it.
  static String? emailError(String email) =>
      email.length <= emailMaxLength && _emailPattern.hasMatch(email)
      ? null
      : 'Enter a valid email address.';

  /// The rule for a new password, or null when [password] follows it.
  /// Passwords are never trimmed.
  static String? newPasswordError(String password) {
    if (password.length < passwordMinLength) {
      return 'Password must be at least $passwordMinLength characters.';
    }
    if (password.length > passwordMaxLength) {
      return 'Password must be at most $passwordMaxLength characters.';
    }
    return null;
  }
}
