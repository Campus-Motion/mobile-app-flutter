import 'user_facing_exception.dart';

/// A controlled message suitable for display, never a raw server response.
class FitImportException extends UserFacingException {
  const FitImportException(super.message);
}
