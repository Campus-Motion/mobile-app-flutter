import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_app/models/health.dart';
import 'package:mobile_app/screens/app/profile/edit.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';
import 'package:mobile_app/services/user_service.dart';
import 'package:mobile_app/widgets/error_state.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    ApiService.mockMode = true;
    MockDataService().requestOverride = null;
    MockDataService().resetMockHealth();
  });

  tearDown(() {
    MockDataService().requestOverride = null;
    MockDataService().resetMockHealth();
    ApiService.mockMode = false;
  });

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

  TextFormField findDateOfBirthField(WidgetTester tester) {
    return tester.widget<TextFormField>(
      find.ancestor(
        of: find.text('Date of Birth'),
        matching: find.byType(TextFormField),
      ),
    );
  }

  TextFormField findFieldByLabel(WidgetTester tester, String label) {
    return tester.widget<TextFormField>(
      find.ancestor(of: find.text(label), matching: find.byType(TextFormField)),
    );
  }

  testWidgets(
    'starts with empty birth date and blocks saving when consent is ticked without a birth date',
    (tester) async {
      await UserService().deleteHealth();
      await openEditProfile(tester);

      expect(findDateOfBirthField(tester).controller?.text, isEmpty);
      expect(find.text('1998-11-05'), findsNothing);
      expect(find.text('Physical Data (Private)'), findsOneWidget);
      expect(find.textContaining('Encrypted'), findsNothing);

      final consentCheckbox = find.byType(CheckboxListTile);
      await tester.ensureVisible(consentCheckbox);
      await tester.tap(consentCheckbox);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byWidget(findFieldByLabel(tester, 'Weight (kg)')),
        '70',
      );
      await tester.enterText(
        find.byWidget(findFieldByLabel(tester, 'Height (cm)')),
        '178',
      );

      await tapSave(tester);

      expect(find.text('Date of birth is required'), findsOneWidget);
      expect(find.byType(ProfileEditScreen), findsOneWidget);
      expect(await UserService().getHealth(), isNull);
    },
  );

  testWidgets(
    'saving without consent does not require birth date and creates no health record',
    (tester) async {
      await UserService().deleteHealth();
      await openEditProfile(tester);

      expect(findDateOfBirthField(tester).controller?.text, isEmpty);

      await tapSave(tester);

      expect(find.text('Date of birth is required'), findsNothing);
      expect(await UserService().getHealth(), isNull);
    },
  );

  testWidgets(
    'creating health data sends picked YYYY-MM-DD birth date and consent_given_at + 2 years retention',
    (tester) async {
      await UserService().deleteHealth();
      await openEditProfile(tester);

      final consentCheckbox = find.byType(CheckboxListTile);
      await tester.ensureVisible(consentCheckbox);
      await tester.tap(consentCheckbox);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byWidget(findFieldByLabel(tester, 'Weight (kg)')),
        '66',
      );
      await tester.enterText(
        find.byWidget(findFieldByLabel(tester, 'Height (cm)')),
        '174',
      );

      final dobTapTarget = find
          .ancestor(
            of: find.text('Date of Birth'),
            matching: find.byType(GestureDetector),
          )
          .first;
      await tester.ensureVisible(dobTapTarget);
      await tester.tap(dobTapTarget);
      await tester.pumpAndSettle();

      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      final selectedBorn = findDateOfBirthField(tester).controller?.text ?? '';
      expect(selectedBorn, matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));
      expect(selectedBorn, isNot('1998-11-05'));

      await tapSave(tester);

      final saved = await UserService().getHealth();
      expect(saved, isNotNull);
      expect(saved!.born, selectedBorn);
      expect(saved.weightKg, 66.0);
      expect(saved.heightCm, 174.0);
      expect(saved.consentGivenAt, isNotNull);
      expect(
        saved.retainUntil,
        HealthData.computeRetainUntil(saved.consentGivenAt!),
      );
      expect(saved.retainUntil, isNot('2028-03-31'));
    },
  );

  testWidgets(
    'updating existing health record shows YYYY-MM-DD birth date and keeps retain_until unchanged',
    (tester) async {
      MockDataService().resetMockHealth(
        health: {
          'born': '2000-09-14T00:00:00.000Z',
          'weight_kg': 68.0,
          'height_cm': 176.0,
          'consent_given_at': '2025-03-10T10:00:00.000Z',
          'retain_until': '2027-03-10',
        },
      );
      await openEditProfile(tester);

      expect(findDateOfBirthField(tester).controller?.text, '2000-09-14');

      await tester.enterText(
        find.byWidget(findFieldByLabel(tester, 'Weight (kg)')),
        '71',
      );

      await tapSave(tester);

      final updated = await UserService().getHealth();
      expect(updated, isNotNull);
      expect(updated!.born, '2000-09-14');
      expect(updated.weightKg, 71.0);
      expect(updated.retainUntil, '2027-03-10');
    },
  );

  testWidgets(
    'unticking consent clears birth date without a default and deletes health record on save',
    (tester) async {
      await openEditProfile(tester);

      expect(findDateOfBirthField(tester).controller?.text, '2002-04-12');

      final consentCheckbox = find.byType(CheckboxListTile);
      await tester.ensureVisible(consentCheckbox);
      await tester.tap(consentCheckbox);
      await tester.pumpAndSettle();

      expect(findDateOfBirthField(tester).controller?.text, isEmpty);
      expect(find.text('1998-11-05'), findsNothing);

      await tapSave(tester);

      expect(await UserService().getHealth(), isNull);
    },
  );

  testWidgets(
    'shows ErrorState with retry and sends no PUT or POST when preferences fail to load',
    (tester) async {
      final writes = <String>[];
      var failPreferences = true;

      MockDataService().requestOverride = (method, path) {
        if (method == 'PUT' || method == 'POST') {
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
    'shows ErrorState with retry and blocks saving when health fails with 500 (not 404)',
    (tester) async {
      final writes = <String>[];
      var failHealth = true;

      MockDataService().requestOverride = (method, path) {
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
      expect(findDateOfBirthField(tester).controller?.text, '2002-04-12');
      expect(writes, isEmpty);

      await tapSave(tester);

      expect(writes, contains('PUT /health'));
      expect(writes, isNot(contains('POST /health')));
      expect(writes, isNot(contains('DELETE /health')));
    },
  );

  testWidgets(
    'shows ErrorState with retry and sends no PUT or POST when health load fails with a network error',
    (tester) async {
      final writes = <String>[];

      MockDataService().requestOverride = (method, path) {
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
}
