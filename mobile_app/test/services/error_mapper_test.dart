import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_app/services/error_mapper.dart';

void main() {
  group('friendlyErrorMessage', () {
    test('returns the trimmed message for ApiException', () {
      const error = ApiException('  Current password is incorrect  ');
      expect(
        friendlyErrorMessage(error),
        equals('Current password is incorrect'),
      );
      expect(error.toString(), equals('  Current password is incorrect  '));
    });

    test('falls back when ApiException message is blank', () {
      const error = ApiException('   ');
      expect(
        friendlyErrorMessage(error, fallback: 'Custom fallback.'),
        equals('Custom fallback.'),
      );
    });

    test('maps TimeoutException and ClientException to connection message', () {
      expect(
        friendlyErrorMessage(TimeoutException('timed out')),
        contains('Check your connection'),
      );
      expect(
        friendlyErrorMessage(http.ClientException('Failed host lookup')),
        contains('Check your connection'),
      );
    });

    test('returns fallback for unexpected errors without leaking details', () {
      final result = friendlyErrorMessage(
        Exception('500 - {"stack":"internal trace"}'),
        fallback: 'Could not change your password. Please try again.',
      );
      expect(
        result,
        equals('Could not change your password. Please try again.'),
      );
      expect(result, isNot(contains('Exception')));
      expect(result, isNot(contains('500')));
    });
  });
}
