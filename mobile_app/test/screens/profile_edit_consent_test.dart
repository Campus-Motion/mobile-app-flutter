import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile_app/models/health.dart';
import 'package:mobile_app/screens/app/profile/edit.dart';
import 'package:mobile_app/services/api_service.dart';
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

          await tester.ensureVisible(dobTapTarget());
          await tester.tap(dobTapTarget());
          await tester.pumpAndSettle();
          expect(find.byType(DatePickerDialog), findsNothing);

          await tapSave(tester);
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
      'ticking consent and saving sends consent_given_at, YYYY-MM-DD born and weight/height only inside sensitive_data with client_key_version',
      (tester) async {
        await UserService().deleteHealth();
        ApiService.mockMode = false;
        final requests = <_RecordedRequest>[];
        late String pickedBirthDate;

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
          await tester.tap(find.text('OK'));
          await tester.pumpAndSettle();

          pickedBirthDate =
              fieldByLabel(tester, 'Date of Birth').controller?.text ?? '';
          expect(pickedBirthDate, matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));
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
        expect(payload['client_key_version'], 1);
        expect(payload['born'], pickedBirthDate);
        expect(
          payload['retain_until'],
          HealthData.computeRetainUntil(consentAt),
        );
        expect(payload.containsKey('weight_kg'), isFalse);
        expect(payload.containsKey('height_cm'), isFalse);

        expect(payload['sensitive_data'], isA<String>());
        final sensitive =
            json.decode(payload['sensitive_data'] as String)
                as Map<String, dynamic>;
        expect(sensitive['weight_kg'], 68.0);
        expect(sensitive['height_cm'], 175.0);

        expectNoHealthKeysInNonHealthWrites(requests);
      },
    );

    testWidgets(
      'updating an existing consented health record sends PUT /health with YYYY-MM-DD born and encapsulated sensitive_data',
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
        expect(payload['born'], '2000-09-14');
        expect(payload['client_key_version'], 1);
        expect(payload.containsKey('weight_kg'), isFalse);
        expect(payload.containsKey('height_cm'), isFalse);

        final sensitive =
            json.decode(payload['sensitive_data'] as String)
                as Map<String, dynamic>;
        expect(sensitive['weight_kg'], 71.0);
        expect(sensitive['height_cm'], 177.0);
      },
    );

    testWidgets(
      'unticking consent and saving on an account with a health record calls UserService.deleteHealth()',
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

        ApiService.mockMode = true;
        expect(await UserService().getHealth(), isNull);
      },
    );

    testWidgets(
      'invents no default birth date and blocks save with zero writes when consent is ticked without a birth date',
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
      },
    );

    testWidgets(
      'failed health load (HTTP 500) blocks saving and never overwrites the existing record, then updates via PUT after retry',
      (tester) async {
        final writes = <String>[];
        var failHealth = true;

        mockData.requestOverride = (method, path) {
          if (method == 'POST' || method == 'PUT' || method == 'DELETE') {
            writes.add('$method $path');
          }
          if (failHealth && method == 'GET' && path == '/health') {
            return http.Response('{"detail":"server error"}', 500);
          }
          return null;
        };

        await openEditProfile(tester);

        expect(find.byType(ErrorState), findsOneWidget);
        expect(find.text('Save'), findsNothing);
        expect(find.byType(CheckboxListTile), findsNothing);
        expect(writes, isEmpty);

        failHealth = false;
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();

        expect(find.byType(ErrorState), findsNothing);
        expect(find.text('Save'), findsOneWidget);
        expect(
          fieldByLabel(tester, 'Date of Birth').controller?.text,
          '2002-04-12',
        );

        await tapSave(tester);

        expect(writes, contains('PUT /health'));
        expect(writes, isNot(contains('POST /health')));
        expect(writes, isNot(contains('DELETE /health')));
      },
    );

    testWidgets(
      'failed health load (HTTP 403) blocks saving and sends zero health writes',
      (tester) async {
        ApiService.mockMode = false;
        final requests = <_RecordedRequest>[];

        await http.runWithClient(
          () async {
            await openEditProfile(tester);

            expect(find.byType(ErrorState), findsOneWidget);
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
      'failed health load (network error) blocks saving and sends zero writes',
      (tester) async {
        final writes = <String>[];

        mockData.requestOverride = (method, path) {
          if (method == 'POST' || method == 'PUT' || method == 'DELETE') {
            writes.add('$method $path');
          }
          if (method == 'GET' && path == '/health') {
            throw const SocketException('Failed host lookup');
          }
          return null;
        };

        await openEditProfile(tester);

        expect(find.byType(ErrorState), findsOneWidget);
        expect(find.text('Save'), findsNothing);
        expect(find.byType(CheckboxListTile), findsNothing);
        expect(writes, isEmpty);
      },
    );
  });
}
