import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/screens/app/organizations/propose.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';
import 'package:mobile_app/widgets/app_button.dart';

void main() {
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    await AuthService().enterDemoMode();
    MockDataService().resetMockOrganizations();
  });

  tearDown(() async {
    MockDataService().resetMockOrganizations();
    await ApiService().clearToken();
    ApiService.mockMode = false;
  });

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 3000);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(
      const MaterialApp(home: ProposeOrganizationScreen()),
    );
    await tester.pumpAndSettle();
  }

  Finder field(String label) => find.widgetWithText(TextFormField, label);

  bool sendEnabled(WidgetTester tester) =>
      tester
          .widget<AppButton>(find.widgetWithText(AppButton, 'Send'))
          .onPressed !=
      null;

  Future<void> fill(WidgetTester tester, {required String url}) async {
    await tester.enterText(field('Club name'), 'New Club');
    await tester.enterText(field('Strava club URL'), url);
    await tester.enterText(field('Short description'), 'Weekly rides.');
    await tester.enterText(field('Contact name'), 'Alex Martin');
    await tester.pump();
  }

  test('validates Strava club links', () {
    const valid = [
      'https://www.strava.com/clubs/123456',
      'https://strava.com/clubs/lakeside-runners/',
    ];
    const invalid = [
      'http://www.strava.com/clubs/1',
      'https://www.strava.com/athletes/1',
      'https://evil.com/strava.com/clubs/1',
      '',
    ];
    for (final url in valid) {
      expect(ProposeOrganizationScreen.validateStravaUrl(url), isNull);
    }
    for (final url in invalid) {
      expect(ProposeOrganizationScreen.validateStravaUrl(url), isNotNull);
    }
  });

  testWidgets('prefills the email and keeps Send disabled until valid', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('robin.doe@epfl.ch'), findsOneWidget);
    expect(find.text('0/500'), findsOneWidget);

    await fill(tester, url: 'https://www.strava.com/athletes/1');
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    expect(
      find.text('Use the club link, like https://www.strava.com/clubs/123456'),
      findsOneWidget,
    );
    expect(sendEnabled(tester), isFalse);

    await tester.enterText(
      field('Strava club URL'),
      'https://www.strava.com/clubs/new-club',
    );
    await tester.pump();
    expect(sendEnabled(tester), isTrue);

    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    expect(sendEnabled(tester), isFalse, reason: 'consent is required');
  });

  testWidgets('a valid form submits and thanks the sender', (tester) async {
    await pump(tester);
    await fill(tester, url: 'https://www.strava.com/clubs/new-club');
    await tester.tap(find.byType(Checkbox));
    await tester.pump();

    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();

    expect(
      find.text("Thanks! We'll review your club and get back to you by email."),
      findsOneWidget,
    );
  });

  testWidgets('a club already proposed shows the server message', (
    tester,
  ) async {
    await pump(tester);
    // Proposal 1 in the mock data is pending for this link.
    await fill(
      tester,
      url: 'https://www.strava.com/clubs/dorigny-cycling-club',
    );
    await tester.tap(find.byType(Checkbox));
    await tester.pump();

    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();

    expect(find.text('This club has already been proposed'), findsOneWidget);
    expect(find.text('Send'), findsOneWidget);
  });
}
