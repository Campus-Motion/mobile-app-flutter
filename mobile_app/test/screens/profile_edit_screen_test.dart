import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile_app/models/health.dart';
import 'package:mobile_app/screens/app/profile/edit.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/health_key_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';
import 'package:mobile_app/services/user_service.dart';
import 'package:mobile_app/widgets/error_state.dart';

const List<String> _healthPayloadKeys = [
  'weight_kg',
  'height_cm',
  'born',
  'sensitive_data',
  'consent_given_at',
  'retain_until',
  'client_key_version',
];

class _RecordedRequest {
  _RecordedRequest(this.method, this.path, this.rawBody);

  final String method;
  final String path;
  final String rawBody;

  Map<String, dynamic>? get jsonBody =>
      rawBody.isEmpty ? null : json.decode(rawBody) as Map<String, dynamic>;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final mockData = MockDataService();

  setUp(() {
    ApiService.mockMode = true;
    HealthKeyService().useDemoKey();
    mockData
      ..requestOverride = null
      ..setMockUserProfile(userId: 1)
      ..resetMockHealth();
  });

  tearDown(() {
    mockData
      ..requestOverride = null
      ..setMockUserProfile(userId: 1)
      ..resetMockHealth();
    ApiService.mockMode = false;
  });

  MockClient recordingClient(
    List<_RecordedRequest> requests, {
    http.Response? Function(http.Request request)? override,
  }) {
    return MockClient((request) async {
      requests.add(
        _RecordedRequest(request.method, request.url.path, request.body),
      );
      final custom = override?.call(request);
      if (custom != null) return custom;
      return switch (request.method) {
        'GET' => mockData.handleGet(request.url.path, headers: request.headers),
        'POST' => mockData.handlePost(request.url.path, request.body),
        'PUT' => mockData.handlePut(request.url.path, request.body),
        'DELETE' => mockData.handleDelete(request.url.path),
        _ => http.Response('{"message":"Method not allowed"}', 405),
      };
    });
  }

  Future<void> openEditProfile(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => const ProfileEditScreen(),
                ),
              ),
              child: const Text('Open Edit'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open Edit'));
    await tester.pumpAndSettle();
  }

  Future<void> tapSave(WidgetTester tester) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final saveFinder = find.text('Save');
    final scrollable = tester.state<ScrollableState>(
      find.ancestor(of: saveFinder, matching: find.byType(Scrollable)).first,
    );
    scrollable.position.jumpTo(0);
    await tester.pumpAndSettle();
    await tester.tap(saveFinder);
    await tester.pumpAndSettle();
  }

  TextFormField fieldByLabel(WidgetTester tester, String label) {
    return tester.widget<TextFormField>(
      find.ancestor(of: find.text(label), matching: find.byType(TextFormField)),
    );
  }

  Finder dobTapTarget() {
    return find
        .ancestor(
          of: find.text('Date of Birth'),
          matching: find.byType(GestureDetector),
        )
        .first;
  }

  void expectNoHealthKeysInNonHealthWrites(List<_RecordedRequest> requests) {
    final nonHealthWrites = requests.where(
      (r) => (r.method == 'POST' || r.method == 'PUT') && r.path != '/health',
    );
    for (final request in nonHealthWrites) {
      final body = request.jsonBody;
      if (body == null) continue;
      for (final key in _healthPayloadKeys) {
        expect(
          body.containsKey(key),
          isFalse,
          reason: '${request.method} ${request.path} must not contain $key',
        );
      }
    }
  }

  group('ProfileEditScreen GDPR consent rules', () {
    testWidgets(
      'disables health fields, ignores date picker tap and sends nothing health-related while consent is unticked',
      (tester) async {
        await UserService().deleteHealth();
        ApiService.mockMode = false;
        final requests = <_RecordedRequest>[];

        await http.runWithClient(() async {
          await openEditProfile(tester);

          final checkbox = tester.widget<CheckboxListTile>(
            find.byType(CheckboxListTile),
          );
          expect(checkbox.value, isFalse);
          expect(fieldByLabel(tester, 'Weight (kg)').enabled, isFalse);
          expect(fieldByLabel(tester, 'Height (cm)').enabled, isFalse);
          expect(fieldByLabel(tester, 'Date of Birth').enabled, isFalse);
          expect(
            fieldByLabel(tester, 'Date of Birth').controller?.text,
            isEmpty,
          );

          await tester.ensureVisible(dobTapTarget());
          await tester.tap(dobTapTarget());
          await tester.pumpAndSettle();
          expect(find.byType(DatePickerDialog), findsNothing);

          await tapSave(tester);
          expect(find.text('Date of birth is required'), findsNothing);
        }, () => recordingClient(requests));

        final healthWrites = requests.where(
          (r) => r.path == '/health' && r.method != 'GET',
        );
        expect(healthWrites, isEmpty);
        expect(
          requests.where((r) => r.method == 'PUT' && r.path == '/users/me'),
          hasLength(1),
        );
        expect(
          requests.where(
            (r) => r.method == 'PUT' && r.path == '/users/me/preferences',
          ),
          hasLength(1),
        );
        expectNoHealthKeysInNonHealthWrites(requests);

        ApiService.mockMode = true;
        expect(await UserService().getHealth(), isNull);
      },
    );

    testWidgets(
      'ticking then unticking consent on a new record clears and re-disables fields and sends no health write',
      (tester) async {
        await UserService().deleteHealth();
        ApiService.mockMode = false;
        final requests = <_RecordedRequest>[];

        await http.runWithClient(() async {
          await openEditProfile(tester);

          final consentBox = find.byType(CheckboxListTile);
          await tester.ensureVisible(consentBox);
          await tester.tap(consentBox);
          await tester.pumpAndSettle();

          expect(fieldByLabel(tester, 'Weight (kg)').enabled, isTrue);
          expect(fieldByLabel(tester, 'Height (cm)').enabled, isTrue);
          expect(fieldByLabel(tester, 'Date of Birth').enabled, isTrue);

          await tester.enterText(
            find.byWidget(fieldByLabel(tester, 'Weight (kg)')),
            '69',
          );
          await tester.enterText(
            find.byWidget(fieldByLabel(tester, 'Height (cm)')),
            '177',
          );
          await tester.ensureVisible(dobTapTarget());
          await tester.tap(dobTapTarget());
          await tester.pumpAndSettle();
          await tester.tap(find.text('OK'));
          await tester.pumpAndSettle();

          await tester.ensureVisible(consentBox);
          await tester.tap(consentBox);
          await tester.pumpAndSettle();

          expect(fieldByLabel(tester, 'Weight (kg)').enabled, isFalse);
          expect(fieldByLabel(tester, 'Height (cm)').enabled, isFalse);
          expect(fieldByLabel(tester, 'Date of Birth').enabled, isFalse);
          expect(fieldByLabel(tester, 'Weight (kg)').controller?.text, isEmpty);
          expect(fieldByLabel(tester, 'Height (cm)').controller?.text, isEmpty);
          expect(
            fieldByLabel(tester, 'Date of Birth').controller?.text,
            isEmpty,
          );

          await tapSave(tester);
        }, () => recordingClient(requests));

        final healthWrites = requests.where(
          (r) => r.path == '/health' && r.method != 'GET',
        );
        expect(healthWrites, isEmpty);
        expectNoHealthKeysInNonHealthWrites(requests);
      },
    );

    testWidgets(
      'starts with empty birth date, shows private heading and blocks save with zero writes when consent is ticked without a birth date',
      (tester) async {
        await UserService().deleteHealth();
        ApiService.mockMode = false;
        final requests = <_RecordedRequest>[];

        await http.runWithClient(() async {
          await openEditProfile(tester);

          expect(
            fieldByLabel(tester, 'Date of Birth').controller?.text,
            isEmpty,
          );
          expect(find.text('1998-11-05'), findsNothing);
          expect(find.text('Physical Data (Private)'), findsOneWidget);
          expect(find.textContaining('Encrypted'), findsNothing);

          final consentBox = find.byType(CheckboxListTile);
          await tester.ensureVisible(consentBox);
          await tester.tap(consentBox);
          await tester.pumpAndSettle();

          await tester.enterText(
            find.byWidget(fieldByLabel(tester, 'Weight (kg)')),
            '65',
          );
          await tester.enterText(
            find.byWidget(fieldByLabel(tester, 'Height (cm)')),
            '172',
          );

          await tapSave(tester);

          expect(find.text('Date of birth is required'), findsOneWidget);
          expect(find.byType(ProfileEditScreen), findsOneWidget);
        }, () => recordingClient(requests));

        final writes = requests.where(
          (r) =>
              r.method == 'POST' || r.method == 'PUT' || r.method == 'DELETE',
        );
        expect(writes, isEmpty);

        ApiService.mockMode = true;
        expect(await UserService().getHealth(), isNull);
      },
    );

    testWidgets(
      'ticking consent and saving sends consent_given_at, picked YYYY-MM-DD born, 2-year retention and weight/height only inside sensitive_data with client_key_version',
      (tester) async {
        await UserService().deleteHealth();
        ApiService.mockMode = false;
        final requests = <_RecordedRequest>[];

        final now = DateTime.now();
        final initialDate = DateTime(now.year - 20, now.month, now.day);
        final targetDay = initialDate.day == 15 ? 14 : 15;
        final expectedBorn = HealthData.formatDate(
          DateTime(initialDate.year, initialDate.month, targetDay),
        );

        await http.runWithClient(() async {
          await openEditProfile(tester);

          final consentBox = find.byType(CheckboxListTile);
          await tester.ensureVisible(consentBox);
          await tester.tap(consentBox);
          await tester.pumpAndSettle();

          await tester.enterText(
            find.byWidget(fieldByLabel(tester, 'Weight (kg)')),
            '68',
          );
          await tester.enterText(
            find.byWidget(fieldByLabel(tester, 'Height (cm)')),
            '175',
          );

          await tester.ensureVisible(dobTapTarget());
          await tester.tap(dobTapTarget());
          await tester.pumpAndSettle();

          await tester.tap(
            find.descendant(
              of: find.byType(DatePickerDialog),
              matching: find.text('$targetDay'),
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text('OK'));
          await tester.pumpAndSettle();

          final pickedBirthDate =
              fieldByLabel(tester, 'Date of Birth').controller?.text ?? '';
          expect(pickedBirthDate, matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));
          expect(pickedBirthDate, expectedBorn);
          expect(pickedBirthDate, isNot('1998-11-05'));

          await tapSave(tester);
        }, () => recordingClient(requests));

        final postHealthRequests = requests
            .where((r) => r.method == 'POST' && r.path == '/health')
            .toList();
        expect(postHealthRequests, hasLength(1));
        expect(
          requests.where(
            (r) =>
                r.path == '/health' &&
                (r.method == 'PUT' || r.method == 'DELETE'),
          ),
          isEmpty,
        );

        final payload = postHealthRequests.single.jsonBody!;
        expect(payload['consent_given_at'], isA<String>());
        final consentAt = DateTime.parse(payload['consent_given_at'] as String);
        expect(payload['client_key_version'], HealthData.encryptedKeyVersion);
        expect(
          payload['retain_until'],
          HealthData.computeRetainUntil(consentAt),
        );
        expect(payload['retain_until'], isNot('2028-03-31'));
        expect(payload.containsKey('born'), isFalse);
        expect(payload.containsKey('weight_kg'), isFalse);
        expect(payload.containsKey('height_cm'), isFalse);
        expect(
          postHealthRequests.single.rawBody,
          isNot(contains(expectedBorn)),
        );

        expect(payload['sensitive_data'], isA<String>());
        final sensitive =
            json.decode(
                  await HealthKeyService().decrypt(
                    payload['sensitive_data'] as String,
                  ),
                )
                as Map<String, dynamic>;
        expect(sensitive['weight_kg'], 68.0);
        expect(sensitive['height_cm'], 175.0);
        expect(sensitive['born'], expectedBorn);

        expectNoHealthKeysInNonHealthWrites(requests);

        ApiService.mockMode = true;
        final saved = await UserService().getHealth();
        expect(saved, isNotNull);
        expect(saved!.born, expectedBorn);
        expect(saved.weightKg, 68.0);
        expect(saved.heightCm, 175.0);
        expect(
          saved.retainUntil,
          HealthData.computeRetainUntil(saved.consentGivenAt!),
        );
      },
    );

    testWidgets(
      'updating an existing consented health record sends PUT /health with YYYY-MM-DD born, unchanged retain_until and encapsulated sensitive_data',
      (tester) async {
        mockData.resetMockHealth(
          health: {
            'born': '2000-09-14T00:00:00.000Z',
            'weight_kg': 68.0,
            'height_cm': 176.0,
            'consent_given_at': '2025-03-10T10:00:00.000Z',
            'retain_until': '2027-03-10',
          },
        );
        ApiService.mockMode = false;
        final requests = <_RecordedRequest>[];

        await http.runWithClient(() async {
          await openEditProfile(tester);

          expect(
            tester
                .widget<CheckboxListTile>(find.byType(CheckboxListTile))
                .value,
            isTrue,
          );
          expect(
            fieldByLabel(tester, 'Date of Birth').controller?.text,
            '2000-09-14',
          );

          await tester.enterText(
            find.byWidget(fieldByLabel(tester, 'Weight (kg)')),
            '71',
          );
          await tester.enterText(
            find.byWidget(fieldByLabel(tester, 'Height (cm)')),
            '177',
          );

          await tapSave(tester);
        }, () => recordingClient(requests));

        final putHealthRequests = requests
            .where((r) => r.method == 'PUT' && r.path == '/health')
            .toList();
        expect(putHealthRequests, hasLength(1));
        expect(
          requests.where(
            (r) =>
                r.path == '/health' &&
                (r.method == 'POST' || r.method == 'DELETE'),
          ),
          isEmpty,
        );

        final payload = putHealthRequests.single.jsonBody!;
        expect(payload['consent_given_at'], '2025-03-10T10:00:00.000Z');
        expect(payload['retain_until'], '2027-03-10');
        expect(payload['client_key_version'], HealthData.encryptedKeyVersion);
        expect(payload.containsKey('born'), isFalse);
        expect(payload.containsKey('weight_kg'), isFalse);
        expect(payload.containsKey('height_cm'), isFalse);
        expect(putHealthRequests.single.rawBody, isNot(contains('2000-09-14')));

        final sensitive =
            json.decode(
                  await HealthKeyService().decrypt(
                    payload['sensitive_data'] as String,
                  ),
                )
                as Map<String, dynamic>;
        expect(sensitive['weight_kg'], 71.0);
        expect(sensitive['height_cm'], 177.0);
        expect(sensitive['born'], '2000-09-14');

        expectNoHealthKeysInNonHealthWrites(requests);

        ApiService.mockMode = true;
        final updated = await UserService().getHealth();
        expect(updated, isNotNull);
        expect(updated!.born, '2000-09-14');
        expect(updated.weightKg, 71.0);
        expect(updated.heightCm, 177.0);
        expect(updated.retainUntil, '2027-03-10');
      },
    );

    testWidgets(
      'unticking consent clears birth date without a default and calls UserService.deleteHealth() on save',
      (tester) async {
        ApiService.mockMode = false;
        final requests = <_RecordedRequest>[];

        await http.runWithClient(() async {
          await openEditProfile(tester);

          expect(
            tester
                .widget<CheckboxListTile>(find.byType(CheckboxListTile))
                .value,
            isTrue,
          );
          expect(
            fieldByLabel(tester, 'Date of Birth').controller?.text,
            '2002-04-12',
          );

          final consentBox = find.byType(CheckboxListTile);
          await tester.ensureVisible(consentBox);
          await tester.tap(consentBox);
          await tester.pumpAndSettle();

          expect(fieldByLabel(tester, 'Weight (kg)').enabled, isFalse);
          expect(fieldByLabel(tester, 'Height (cm)').enabled, isFalse);
          expect(fieldByLabel(tester, 'Date of Birth').enabled, isFalse);
          expect(
            fieldByLabel(tester, 'Date of Birth').controller?.text,
            isEmpty,
          );
          expect(find.text('1998-11-05'), findsNothing);
          expect(
            requests.where((r) => r.method == 'DELETE' && r.path == '/health'),
            isEmpty,
          );

          await tapSave(tester);
        }, () => recordingClient(requests));

        expect(
          requests.where((r) => r.method == 'DELETE' && r.path == '/health'),
          hasLength(1),
        );
        expect(
          requests.where(
            (r) =>
                r.path == '/health' &&
                (r.method == 'POST' || r.method == 'PUT'),
          ),
          isEmpty,
        );
        expectNoHealthKeysInNonHealthWrites(requests);

        ApiService.mockMode = true;
        expect(await UserService().getHealth(), isNull);
      },
    );
  });

  group('ProfileEditScreen load failure guards', () {
    testWidgets(
      'shows ErrorState with retry and sends no PUT or POST when preferences fail to load',
      (tester) async {
        final writes = <String>[];
        var failPreferences = true;

        mockData.requestOverride = (method, path) {
          if (method == 'PUT' || method == 'POST' || method == 'DELETE') {
            writes.add('$method $path');
          }
          if (failPreferences &&
              method == 'GET' &&
              path == '/users/me/preferences') {
            return http.Response('{"detail":"server error"}', 500);
          }
          return null;
        };

        await openEditProfile(tester);

        expect(find.byType(ErrorState), findsOneWidget);
        expect(
          find.text('Could not load your preferences. Please try again.'),
          findsOneWidget,
        );
        expect(find.text('Retry'), findsOneWidget);
        expect(find.text('Save'), findsNothing);
        expect(find.byType(DropdownButtonFormField<String>), findsNothing);
        expect(find.byType(FilterChip), findsNothing);
        expect(writes, isEmpty);

        // Recovering via Retry loads the real preferences and preserves them on save.
        failPreferences = false;
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();

        expect(find.byType(ErrorState), findsNothing);
        expect(find.text('Save'), findsOneWidget);
        expect(writes, isEmpty);

        await tapSave(tester);

        final savedPrefs = await UserService().getPreferences();
        expect(savedPrefs.openToGroups, isTrue);
        expect(savedPrefs.openToNewSports, isTrue);
        expect(savedPrefs.maxDistanceKm, 15.0);
        expect(savedPrefs.preferredSports, ['running', 'trail', 'cycling']);
      },
    );

    testWidgets(
      'shows ErrorState with retry and blocks saving when health fails with HTTP 500, then updates via PUT after retry',
      (tester) async {
        final writes = <String>[];
        var failHealth = true;

        mockData.requestOverride = (method, path) {
          if (method == 'PUT' || method == 'POST' || method == 'DELETE') {
            writes.add('$method $path');
          }
          if (failHealth && method == 'GET' && path == '/health') {
            return http.Response('{"detail":"server error"}', 500);
          }
          return null;
        };

        await openEditProfile(tester);

        expect(find.byType(ErrorState), findsOneWidget);
        expect(
          find.text('Could not load your health data. Please try again.'),
          findsOneWidget,
        );
        expect(find.text('Retry'), findsOneWidget);
        expect(find.text('Save'), findsNothing);
        expect(find.byType(CheckboxListTile), findsNothing);
        expect(writes, isEmpty);

        // Retrying once /health recovers loads the existing record and updates via PUT (never POST).
        failHealth = false;
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();

        expect(find.byType(ErrorState), findsNothing);
        expect(find.text('Save'), findsOneWidget);
        expect(
          fieldByLabel(tester, 'Date of Birth').controller?.text,
          '2002-04-12',
        );
        expect(writes, isEmpty);

        await tapSave(tester);

        expect(writes, contains('PUT /health'));
        expect(writes, isNot(contains('POST /health')));
        expect(writes, isNot(contains('DELETE /health')));
      },
    );

    testWidgets(
      'shows ErrorState with retry and blocks saving with zero writes when health fails with HTTP 403',
      (tester) async {
        ApiService.mockMode = false;
        final requests = <_RecordedRequest>[];

        await http.runWithClient(
          () async {
            await openEditProfile(tester);

            expect(find.byType(ErrorState), findsOneWidget);
            expect(
              find.text('Could not load your health data. Please try again.'),
              findsOneWidget,
            );
            expect(find.text('Retry'), findsOneWidget);
            expect(find.text('Save'), findsNothing);
            expect(find.byType(CheckboxListTile), findsNothing);
          },
          () => recordingClient(
            requests,
            override: (request) {
              if (request.method == 'GET' && request.url.path == '/health') {
                return http.Response('{"message":"Forbidden"}', 403);
              }
              return null;
            },
          ),
        );

        expect(
          requests.where(
            (r) =>
                r.method == 'POST' || r.method == 'PUT' || r.method == 'DELETE',
          ),
          isEmpty,
        );
      },
    );

    testWidgets(
      'shows ErrorState with retry and sends no writes when health load fails with a network error',
      (tester) async {
        final writes = <String>[];

        mockData.requestOverride = (method, path) {
          if (method == 'PUT' || method == 'POST' || method == 'DELETE') {
            writes.add('$method $path');
          }
          if (method == 'GET' && path == '/health') {
            throw const SocketException('Failed host lookup');
          }
          return null;
        };

        await openEditProfile(tester);

        expect(find.byType(ErrorState), findsOneWidget);
        expect(
          find.text(
            'Could not load your health data. Check your connection and try again.',
          ),
          findsOneWidget,
        );
        expect(find.text('Retry'), findsOneWidget);
        expect(find.text('Save'), findsNothing);
        expect(find.byType(CheckboxListTile), findsNothing);
        expect(writes, isEmpty);
      },
    );
  });
}
