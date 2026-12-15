import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile_app/models/health.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/health_key_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';
import 'package:mobile_app/services/user_service.dart';

const Map<String, String> _jsonHeaders = {
  'content-type': 'application/json; charset=utf-8',
};

void main() {
  final userService = UserService();
  final mockData = MockDataService();

  setUp(() {
    ApiService.mockMode = true;
    HealthKeyService().useDemoKey();
    mockData
      ..requestOverride = null
      ..resetMockHealth();
  });

  tearDown(() async {
    await HealthKeyService().erase();
    mockData
      ..requestOverride = null
      ..resetMockHealth();
    ApiService.mockMode = false;
  });

  group('UserService.getHealth', () {
    test('returns parsed HealthData on HTTP 200 in mock mode', () async {
      final health = await userService.getHealth();

      expect(health, isNotNull);
      expect(health!.born, '2002-04-12');
      expect(health.weightKg, 68.5);
      expect(health.heightCm, 178.0);
      expect(health.consentGivenAt, isNotNull);
      expect(
        health.retainUntil,
        HealthData.computeRetainUntil(health.consentGivenAt!),
      );
    });

    test('returns null on HTTP 404 when no health record exists', () async {
      ApiService.mockMode = false;
      http.Request? captured;

      final health = await http.runWithClient(
        userService.getHealth,
        () => MockClient((request) async {
          captured = request;
          return http.Response(
            json.encode({'message': 'No health data found'}),
            404,
            headers: _jsonHeaders,
          );
        }),
      );

      expect(captured, isNotNull);
      expect(captured!.method, 'GET');
      expect(captured!.url.path, '/health');
      expect(health, isNull);
    });

    test(
      'throws on HTTP 500, HTTP 403 or network error instead of returning null',
      () async {
        mockData.requestOverride = (method, path) {
          if (method == 'GET' && path == '/health') {
            return http.Response(
              json.encode({'detail': 'server error'}),
              500,
              headers: _jsonHeaders,
            );
          }
          return null;
        };
        await expectLater(userService.getHealth(), throwsException);

        mockData.requestOverride = (method, path) {
          if (method == 'GET' && path == '/health') {
            throw const SocketException('Failed host lookup');
          }
          return null;
        };
        await expectLater(
          userService.getHealth(),
          throwsA(isA<SocketException>()),
        );

        mockData.requestOverride = null;
        ApiService.mockMode = false;
        await expectLater(
          http.runWithClient(
            userService.getHealth,
            () => MockClient(
              (_) async => http.Response(
                json.encode({'message': 'Forbidden'}),
                403,
                headers: _jsonHeaders,
              ),
            ),
          ),
          throwsException,
        );
      },
    );
  });

  group('UserService.createHealth', () {
    test(
      'POST /health sends consent_given_at, YYYY-MM-DD born, retain_until and encapsulates weight and height in sensitive_data with client_key_version',
      () async {
        ApiService.mockMode = false;
        http.Request? captured;
        final consentAt = DateTime.utc(2026, 5, 18, 14, 20);
        final retainUntil = HealthData.computeRetainUntil(consentAt);

        final created = await http.runWithClient(
          () => userService.createHealth(
            HealthData(
              born: '2001-06-15T00:00:00.000Z',
              weightKg: 67.5,
              heightCm: 176.0,
              consentGivenAt: consentAt,
              retainUntil: retainUntil,
            ),
          ),
          () => MockClient((request) async {
            captured = request;
            return http.Response(request.body, 201, headers: _jsonHeaders);
          }),
        );

        expect(captured, isNotNull);
        expect(captured!.method, 'POST');
        expect(captured!.url.path, '/health');

        final payload = json.decode(captured!.body) as Map<String, dynamic>;
        expect(payload['consent_given_at'], consentAt.toIso8601String());
        expect(payload['retain_until'], '2028-05-18');
        expect(payload['client_key_version'], HealthData.encryptedKeyVersion);
        expect(payload.containsKey('born'), isFalse);
        expect(payload.containsKey('weight_kg'), isFalse);
        expect(payload.containsKey('height_cm'), isFalse);
        expect(captured!.body, isNot(contains('67.5')));
        expect(captured!.body, isNot(contains('2001-06-15')));

        final sensitive =
            json.decode(
                  await HealthKeyService().decrypt(
                    payload['sensitive_data'] as String,
                  ),
                )
                as Map<String, dynamic>;
        expect(sensitive['weight_kg'], 67.5);
        expect(sensitive['height_cm'], 176.0);
        expect(sensitive['born'], '2001-06-15');

        expect(created.born, '2001-06-15');
        expect(created.weightKg, 67.5);
        expect(created.heightCm, 176.0);
        expect(created.clientKeyVersion, HealthData.encryptedKeyVersion);
        expect(created.consentGivenAt, consentAt);
        expect(created.retainUntil, '2028-05-18');
      },
    );

    test(
      'POST /health omits born instead of inventing a default date when missing or invalid',
      () async {
        ApiService.mockMode = false;
        final capturedBodies = <Map<String, dynamic>>[];

        await http.runWithClient(
          () async {
            await userService.createHealth(
              HealthData(
                born: null,
                weightKg: 65.0,
                heightCm: 170.0,
                consentGivenAt: DateTime.utc(2026, 5, 18),
              ),
            );
            await userService.createHealth(
              HealthData(
                born: 'not-a-date',
                weightKg: 65.0,
                heightCm: 170.0,
                consentGivenAt: DateTime.utc(2026, 5, 18),
              ),
            );
          },
          () => MockClient((request) async {
            capturedBodies.add(
              json.decode(request.body) as Map<String, dynamic>,
            );
            return http.Response(request.body, 201, headers: _jsonHeaders);
          }),
        );

        expect(capturedBodies, hasLength(2));
        for (final body in capturedBodies) {
          expect(body.containsKey('born'), isFalse);
          expect(body.containsKey('weight_kg'), isFalse);
          expect(body.containsKey('height_cm'), isFalse);
        }
      },
    );

    test(
      'persists in mock mode and throws when the server does not return 201',
      () async {
        await userService.deleteHealth();
        expect(await userService.getHealth(), isNull);

        final consentAt = DateTime.utc(2026, 6, 1, 8, 0);
        final saved = await userService.createHealth(
          HealthData(
            born: '2000-08-22',
            weightKg: 62.0,
            heightCm: 169.0,
            consentGivenAt: consentAt,
            retainUntil: HealthData.computeRetainUntil(consentAt),
          ),
        );
        expect(saved.born, '2000-08-22');
        expect(saved.weightKg, 62.0);
        expect(saved.heightCm, 169.0);

        final reloaded = await userService.getHealth();
        expect(reloaded, isNotNull);
        expect(reloaded!.born, '2000-08-22');
        expect(reloaded.retainUntil, '2028-06-01');

        ApiService.mockMode = false;
        for (final statusCode in [200, 400]) {
          await expectLater(
            http.runWithClient(
              () => userService.createHealth(saved),
              () => MockClient(
                (_) async => http.Response(
                  json.encode({'message': 'Unexpected status'}),
                  statusCode,
                  headers: _jsonHeaders,
                ),
              ),
            ),
            throwsException,
          );
        }
      },
    );
  });

  group('UserService.updateHealth', () {
    test(
      'PUT /health sends consent_given_at, YYYY-MM-DD born, retain_until and encapsulates weight and height in sensitive_data with client_key_version',
      () async {
        ApiService.mockMode = false;
        http.Request? captured;
        final consentAt = DateTime.utc(2025, 3, 10, 10, 0);

        final updated = await http.runWithClient(
          () => userService.updateHealth(
            HealthData(
              born: '1999-11-23',
              weightKg: 72.0,
              heightCm: 181.0,
              clientKeyVersion: 2,
              consentGivenAt: consentAt,
              retainUntil: '2027-03-10',
            ),
          ),
          () => MockClient((request) async {
            captured = request;
            return http.Response(request.body, 200, headers: _jsonHeaders);
          }),
        );

        expect(captured, isNotNull);
        expect(captured!.method, 'PUT');
        expect(captured!.url.path, '/health');

        final payload = json.decode(captured!.body) as Map<String, dynamic>;
        expect(payload['consent_given_at'], consentAt.toIso8601String());
        expect(payload['retain_until'], '2027-03-10');
        expect(payload['client_key_version'], HealthData.encryptedKeyVersion);
        expect(payload.containsKey('born'), isFalse);
        expect(payload.containsKey('weight_kg'), isFalse);
        expect(payload.containsKey('height_cm'), isFalse);

        final sensitive =
            json.decode(
                  await HealthKeyService().decrypt(
                    payload['sensitive_data'] as String,
                  ),
                )
                as Map<String, dynamic>;
        expect(sensitive['weight_kg'], 72.0);
        expect(sensitive['height_cm'], 181.0);
        expect(sensitive['born'], '1999-11-23');

        expect(updated.weightKg, 72.0);
        expect(updated.heightCm, 181.0);
        expect(updated.clientKeyVersion, 2);
        expect(updated.retainUntil, '2027-03-10');
      },
    );

    test(
      'updates the stored record in mock mode and throws on non-200',
      () async {
        final existing = (await userService.getHealth())!;
        final updated = await userService.updateHealth(
          HealthData(
            born: existing.born,
            weightKg: 70.5,
            heightCm: 179.0,
            consentGivenAt: existing.consentGivenAt,
            retainUntil: existing.retainUntil,
          ),
        );
        expect(updated.weightKg, 70.5);
        expect(updated.heightCm, 179.0);

        final reloaded = await userService.getHealth();
        expect(reloaded!.weightKg, 70.5);
        expect(reloaded.heightCm, 179.0);

        ApiService.mockMode = false;
        await expectLater(
          http.runWithClient(
            () => userService.updateHealth(updated),
            () => MockClient(
              (_) async => http.Response(
                json.encode({'message': 'Bad request'}),
                400,
                headers: _jsonHeaders,
              ),
            ),
          ),
          throwsException,
        );
      },
    );
  });

  group('UserService.deleteHealth', () {
    test('sends DELETE /health and removes the mock health record', () async {
      ApiService.mockMode = false;
      http.Request? captured;

      await http.runWithClient(
        userService.deleteHealth,
        () => MockClient((request) async {
          captured = request;
          return http.Response(
            json.encode({'message': 'Health data deleted successfully'}),
            200,
            headers: _jsonHeaders,
          );
        }),
      );

      expect(captured, isNotNull);
      expect(captured!.method, 'DELETE');
      expect(captured!.url.path, '/health');

      ApiService.mockMode = true;
      expect(await userService.getHealth(), isNotNull);
      await userService.deleteHealth();
      expect(await userService.getHealth(), isNull);
    });

    test('throws on non-200 status', () async {
      mockData.requestOverride = (method, path) {
        if (method == 'DELETE' && path == '/health') {
          return http.Response(
            json.encode({'message': 'Server error'}),
            500,
            headers: _jsonHeaders,
          );
        }
        return null;
      };
      await expectLater(userService.deleteHealth(), throwsException);

      mockData.requestOverride = null;
      ApiService.mockMode = false;
      await expectLater(
        http.runWithClient(
          userService.deleteHealth,
          () => MockClient(
            (_) async => http.Response(
              json.encode({'message': 'Not found'}),
              404,
              headers: _jsonHeaders,
            ),
          ),
        ),
        throwsException,
      );
    });
  });
}
