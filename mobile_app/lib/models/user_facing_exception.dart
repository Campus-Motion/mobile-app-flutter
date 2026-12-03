/// An exception whose [message] is safe and intended to be shown to users.
///
/// Never include raw HTTP status codes, stack traces, URLs or unparsed server
/// response bodies in a [UserFacingException].
class UserFacingException implements Exception {
  const UserFacingException(this.message);

  final String message;

  @override
  String toString() => message;
}
