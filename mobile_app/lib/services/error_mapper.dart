import 'dart:async';

import 'package:http/http.dart' as http;

/// An error carrying a server-provided message safe to display to the user.
class ApiException implements Exception {
  const ApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Maps a service error to a plain-language sentence safe for the UI.
///
/// Server messages intended for users ([ApiException]) are preserved; network
/// errors and timeouts map to a connection prompt; all other errors return
/// [fallback] without leaking exception types, status codes, or response bodies.
String friendlyErrorMessage(
  Object error, {
  String fallback = 'Something went wrong. Please try again.',
}) {
  if (error is ApiException) {
    final trimmed = error.message.trim();
    if (trimmed.isNotEmpty) {
      return trimmed;
    }
  }
  if (error is TimeoutException ||
      error is http.ClientException ||
      error.runtimeType.toString().contains('SocketException')) {
    return 'Unable to reach the server. Check your connection and try again.';
  }
  return fallback;
}
