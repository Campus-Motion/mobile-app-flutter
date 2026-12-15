import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/screens/auth/sign_up.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';
import 'package:mobile_app/widgets/terms_dialog.dart';

void main() {
  // The test font is wider than the real one; scale it down so the existing
  // rows fit and layout overflow is not reported.
  Widget buildSignUpApp() {
    return MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: const TextScaler.linear(0.6)),
        child: child!,
      ),
      home: const SignUpScreen(),
      routes: {
        AppRoutes.dashboard: (_) => const Scaffold(body: Text('Dashboard')),
      },
    );
  }

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    ApiService.mockMode = true;
    MockDataService().resetMockRegistration();
    await ApiService().clearToken();
  });

  tearDown(() async {
    MockDataService().resetMockRegistration();
    await ApiService().clearToken();
    ApiService.mockMode = false;
  });

  ElevatedButton createAccountButton(WidgetTester tester) {
    return tester.widget<ElevatedButton>(
      find.ancestor(
        of: find.text('Create Account').last,
        matching: find.byType(ElevatedButton),
      ),
    );
  }

  testWidgets(
    'acceptance checkbox starts unticked and Create Account stays disabled until ticked',
    (tester) async {
      await tester.pumpWidget(buildSignUpApp());

      final checkbox = tester.widget<Checkbox>(find.byType(Checkbox));
      expect(checkbox.value, isFalse);
      expect(createAccountButton(tester).onPressed, isNull);

      await tester.ensureVisible(find.byType(Checkbox));
      await tester.tap(find.byType(Checkbox));
      await tester.pump();

      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
      expect(createAccountButton(tester).onPressed, isNotNull);

      await tester.tap(find.byType(Checkbox));
      await tester.pump();

      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);
      expect(createAccountButton(tester).onPressed, isNull);
    },
  );

  testWidgets('tapping Terms of Service opens TermsDialog', (tester) async {
    await tester.pumpWidget(buildSignUpApp());

    final termsRange = find.textRange.ofSubstring('Terms of Service');
    await tester.ensureVisible(find.byType(Checkbox));
    await tester.tapOnText(termsRange);
    await tester.pumpAndSettle();

    expect(find.byType(TermsDialog), findsOneWidget);
    expect(find.text('Version ${TermsDialog.version}'), findsOneWidget);
    expect(find.text(TermsDialog.sections.first.title), findsOneWidget);

    await tester.tap(find.text('Dismiss'));
    await tester.pumpAndSettle();
    expect(find.byType(TermsDialog), findsNothing);
  });

  testWidgets('tapping Privacy Policy still opens PrivacyPolicyDialog', (
    tester,
  ) async {
    await tester.pumpWidget(buildSignUpApp());

    final privacyRange = find.textRange.ofSubstring('Privacy Policy');
    await tester.ensureVisible(find.byType(Checkbox));
    await tester.tapOnText(privacyRange);
    await tester.pumpAndSettle();

    expect(find.text('Privacy Policy'), findsOneWidget);
    expect(find.text('1. Who is responsible'), findsOneWidget);

    await tester.tap(find.text('Dismiss'));
    await tester.pumpAndSettle();
    expect(find.text('1. Who is responsible'), findsNothing);
  });

  testWidgets(
    'submitting sign-up sends UTC ISO 8601 terms_accepted_at and terms_version in mock mode',
    (tester) async {
      await tester.pumpWidget(buildSignUpApp());

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'claire.runner');
      await tester.enterText(fields.at(1), 'claire.runner@epfl.ch');
      await tester.enterText(fields.at(2), 'StrongPass123!');
      await tester.enterText(fields.at(3), 'StrongPass123!');

      await tester.ensureVisible(find.byType(Checkbox));
      await tester.tap(find.byType(Checkbox));
      await tester.pump();

      final beforeSubmit = DateTime.now().toUtc();
      final submitButton = find.ancestor(
        of: find.text('Create Account').last,
        matching: find.byType(ElevatedButton),
      );
      await tester.ensureVisible(submitButton);
      await tester.tap(submitButton);
      await tester.pumpAndSettle();
      final afterSubmit = DateTime.now().toUtc();

      final recorded = MockDataService().lastRegistrationRequest;
      expect(recorded, isNotNull);
      expect(recorded!['username'], 'claire.runner');
      expect(recorded['email'], 'claire.runner@epfl.ch');
      expect(recorded['terms_version'], TermsDialog.version);

      final acceptedAtRaw = recorded['terms_accepted_at'] as String?;
      expect(acceptedAtRaw, isNotNull);
      expect(acceptedAtRaw!.endsWith('Z'), isTrue);

      final acceptedAt = DateTime.parse(acceptedAtRaw);
      expect(acceptedAt.isUtc, isTrue);
      expect(
        acceptedAt.isBefore(beforeSubmit.subtract(const Duration(seconds: 1))),
        isFalse,
      );
      expect(
        acceptedAt.isAfter(afterSubmit.add(const Duration(seconds: 1))),
        isFalse,
      );
      expect(find.text('Dashboard'), findsOneWidget);
    },
  );

  test('MockDataService rejects registration without terms fields', () {
    final res = MockDataService().handlePost('/auth/register', {
      'username': 'claire.runner',
      'email': 'claire.runner@epfl.ch',
      'password': 'StrongPass123!',
    });

    expect(res.statusCode, 400);
    expect(MockDataService().lastRegistrationRequest, isNull);
  });

  test(
    'AuthService.register normalizes termsAcceptedAt to UTC ISO 8601',
    () async {
      final localTimestamp = DateTime(2026, 5, 10, 14, 30);
      await AuthService().register(
        'claire.runner',
        'claire.runner@epfl.ch',
        'StrongPass123!',
        termsAcceptedAt: localTimestamp,
        termsVersion: TermsDialog.version,
      );

      final recorded = MockDataService().lastRegistrationRequest;
      expect(recorded, isNotNull);
      expect(
        recorded!['terms_accepted_at'],
        localTimestamp.toUtc().toIso8601String(),
      );
      expect((recorded['terms_accepted_at'] as String).endsWith('Z'), isTrue);
      expect(recorded['terms_version'], TermsDialog.version);
    },
  );
}
