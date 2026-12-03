import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:mobile_app/models/user_facing_exception.dart';
import 'network_error_stub.dart' if (dart.library.io) 'network_error_io.dart';

export 'package:mobile_app/models/user_facing_exception.dart';

/// Returns true when [error] indicates a connectivity failure or timeout.
bool isNetworkError(Object error) =>
    error is TimeoutException ||
    error is http.ClientException ||
    isIoNetworkError(error);

/// Extracts a user-facing `message` from a 4xx JSON error [response], or
/// returns `null` for non-4xx, malformed or empty responses.
String? extractServerErrorMessage(http.Response response) {
  if (response.statusCode < 400 || response.statusCode >= 500) {
    return null;
  }
  try {
    final decoded = json.decode(response.body);
    if (decoded is Map<String, dynamic>) {
      final message = decoded['message'];
      if (message is String) {
        final trimmed = message.trim();
        if (trimmed.isNotEmpty) return trimmed;
      }
    }
  } catch (_) {
    // Non-JSON error body; fall back to the generic message.
  }
  return null;
}

/// Maps any thrown [error] to a short, plain-language sentence safe to show in
/// the UI.
///
/// - [UserFacingException] messages (including controlled server messages and
///   [FitImportException]) are returned as-is.
/// - Network errors and timeouts return a "check your connection" prompt.
/// - Everything else returns a generic retry message.
///
/// Pass [action] (for example `'Could not save your profile'`) to prepend what
/// failed before the connection or retry hint.
String friendlyErrorMessage(Object error, {String? action}) {
  if (error is UserFacingException) {
    final message = error.message.trim();
    if (message.isNotEmpty) {
      return message;
    }
  }

  final cleanedAction = action?.trim().replaceFirst(RegExp(r'\.+$'), '') ?? '';
  final prefix = cleanedAction.isNotEmpty ? '$cleanedAction. ' : '';

  if (isNetworkError(error)) {
    return '${prefix}Check your connection and try again.';
  }

  return prefix.isNotEmpty
      ? '${prefix}Please try again.'
      : 'Something went wrong. Please try again.';
}
