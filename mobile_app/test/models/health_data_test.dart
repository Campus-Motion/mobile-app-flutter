import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/health.dart';

void main() {
  group('HealthData serialization', () {
    test(
      'round-trips YYYY-MM-DD born and retain_until and encapsulates metrics',
      () {
        final consentAt = DateTime.utc(2026, 4, 10, 9, 30);
        final payload = {
          'born': '2001-07-19',
          'sensitive_data': json.encode({'weight_kg': 64.5, 'height_cm': 172}),
          'client_key_version': 2,
          'consent_given_at': consentAt.toIso8601String(),
          'retain_until': '2028-04-10',
        };

        final health = HealthData.fromJson(payload);
        expect(health.born, '2001-07-19');
        expect(health.weightKg, 64.5);
        expect(health.heightCm, 172.0);
        expect(health.clientKeyVersion, 2);
        expect(health.consentGivenAt, consentAt);
        expect(health.retainUntil, '2028-04-10');

        final serialized = health.toJson(sensitiveData: 'ciphertext');
        expect(serialized['sensitive_data'], 'ciphertext');
        expect(serialized['retain_until'], '2028-04-10');
        expect(
          serialized['client_key_version'],
          HealthData.encryptedKeyVersion,
        );
        expect(serialized['consent_given_at'], consentAt.toIso8601String());
        expect(serialized.containsKey('born'), isFalse);
        expect(serialized.containsKey('weight_kg'), isFalse);
        expect(serialized.containsKey('height_cm'), isFalse);

        final sensitive = health.toSensitiveJson();
        expect(sensitive['weight_kg'], 64.5);
        expect(sensitive['height_cm'], 172.0);
        expect(sensitive['born'], '2001-07-19');

        final reparsed = HealthData.fromJson(serialized, decrypted: sensitive);
        expect(reparsed.born, '2001-07-19');
        expect(reparsed.retainUntil, '2028-04-10');
        expect(reparsed.weightKg, 64.5);
        expect(reparsed.heightCm, 172.0);
      },
    );

    test('normalizes ISO timestamp dates to YYYY-MM-DD', () {
      final health = HealthData.fromJson({
        'born': '2002-04-12T00:00:00.000Z',
        'retain_until': '2028-05-01T14:22:00.000Z',
      });

      expect(health.born, '2002-04-12');
      expect(health.retainUntil, '2028-05-01');

      expect(health.toSensitiveJson()['born'], '2002-04-12');
      expect(health.toJson(sensitiveData: 'x')['retain_until'], '2028-05-01');
    });

    test('returns null for missing birth date and omits it in toJson', () {
      final missing = HealthData.fromJson({
        'sensitive_data': json.encode({'weight_kg': 70}),
      });
      expect(missing.born, isNull);
      expect(missing.toSensitiveJson().containsKey('born'), isFalse);

      final explicitNull = HealthData.fromJson({'born': null});
      expect(explicitNull.born, isNull);
      expect(explicitNull.toSensitiveJson().containsKey('born'), isFalse);
    });

    test('rejects invalid birth dates instead of returning literal null', () {
      for (final raw in [
        '',
        'null',
        'not-a-date',
        '2002-02-31',
        '2002-13-01',
        '2002-04-12garbage',
      ]) {
        final health = HealthData.fromJson({'born': raw});
        expect(health.born, isNull, reason: 'input: $raw');
        expect(
          health.toSensitiveJson().containsKey('born'),
          isFalse,
          reason: 'input: $raw',
        );
      }
    });
  });

  group('HealthData.computeRetainUntil', () {
    test('adds 2 calendar years in UTC', () {
      expect(
        HealthData.computeRetainUntil(DateTime.utc(2026, 12, 2, 15, 45)),
        '2028-12-02',
      );
    });

    test('clamps Feb 29 consent date to Feb 28 in a non-leap year', () {
      expect(
        HealthData.computeRetainUntil(DateTime.utc(2024, 2, 29, 8, 0)),
        '2026-02-28',
      );
    });
  });
}
