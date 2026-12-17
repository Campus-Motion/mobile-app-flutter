import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/screens/app/admin/organization_edit.dart';
import 'package:mobile_app/screens/app/admin/organizations.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/event_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';
import 'package:mobile_app/services/organization_service.dart';
import 'package:mobile_app/widgets/app_button.dart';
import 'package:mobile_app/widgets/organization_card.dart';

void main() {
  setUp(() async {
    ApiService.mockMode = true;
    MockDataService()
      ..mockRole = 'admin'
      ..setMockUserProfile(userId: 1)
      ..resetMockOrganizations();
    await AuthService().enterDemoMode();
  });

  tearDown(() {
    MockDataService()
      ..mockRole = 'student'
      ..resetMockOrganizations();
    ApiService.mockMode = false;
  });

  Future<void> pumpApp(
    WidgetTester tester,
    Widget home, {
    Size size = const Size(900, 2600),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(
      MaterialApp(home: home, onGenerateRoute: AppRoutes.generateRoute),
    );
    await tester.pumpAndSettle();
  }

  Finder field(String label) => find.widgetWithText(TextFormField, label);

  bool saveEnabled(WidgetTester tester) =>
      tester
          .widget<AppButton>(find.widgetWithText(AppButton, 'Save changes'))
          .onPressed !=
      null;

  group('AdminOrganizationEditScreen validators', () {
    test('validates optional HTTPS logo URLs', () {
      expect(AdminOrganizationEditScreen.validateLogoUrl(''), isNull);
      expect(AdminOrganizationEditScreen.validateLogoUrl('   '), isNull);
      expect(
        AdminOrganizationEditScreen.validateLogoUrl(
          'https://campusmotion.ch/logo.png',
        ),
        isNull,
      );
      for (final invalid in [
        'http://campusmotion.ch/logo.png',
        'not-a-url',
        'https://',
        'https://campusmotion.ch/my logo.png',
      ]) {
        expect(
          AdminOrganizationEditScreen.validateLogoUrl(invalid),
          isNotNull,
          reason: invalid,
        );
      }
    });

    test('validates optional numeric Strava club IDs', () {
      expect(AdminOrganizationEditScreen.validateStravaClubId(''), isNull);
      expect(AdminOrganizationEditScreen.validateStravaClubId('12345'), isNull);
      for (final invalid in ['abc', '12-34', 'dorigny-cc']) {
        expect(
          AdminOrganizationEditScreen.validateStravaClubId(invalid),
          isNotNull,
          reason: invalid,
        );
      }
    });
  });

  group('AdminOrganizationsScreen', () {
    testWidgets('lists all clubs, filters by status and shows relay note', (
      tester,
    ) async {
      await pumpApp(tester, const AdminOrganizationsScreen());

      expect(find.text('Partner clubs'), findsOneWidget);
      expect(
        find.text(
          'The Strava email relay checks announcements every 10 minutes.',
        ),
        findsOneWidget,
      );
      expect(find.text('Lakeside Runners'), findsOneWidget);
      expect(find.text('Campus Road Cycling'), findsOneWidget);
      expect(find.text('Leman Triathlon Club'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Active'));
      await tester.pumpAndSettle();
      expect(find.text('Lakeside Runners'), findsOneWidget);
      expect(find.text('Campus Road Cycling'), findsOneWidget);
      expect(find.text('Leman Triathlon Club'), findsNothing);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Paused'));
      await tester.pumpAndSettle();
      expect(find.text('Leman Triathlon Club'), findsOneWidget);
      expect(find.text('Lakeside Runners'), findsNothing);

      await tester.tap(find.widgetWithText(ChoiceChip, 'All'));
      await tester.pumpAndSettle();
      expect(find.byType(OrganizationCard), findsNWidgets(3));
    });

    testWidgets('pause asks for confirmation, explains effect and hides club', (
      tester,
    ) async {
      await pumpApp(tester, const AdminOrganizationsScreen());

      final lakesideCard = find.ancestor(
        of: find.text('Lakeside Runners'),
        matching: find.byType(OrganizationCard),
      );
      await tester.tap(
        find.descendant(of: lakesideCard, matching: find.text('Pause')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Pause relay for Lakeside Runners?'), findsOneWidget);
      expect(find.textContaining('disappear from the feed'), findsOneWidget);

      // Cancelling keeps the club active.
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(
        (await OrganizationService().getOrganizations()).map((o) => o.id),
        contains(1),
      );

      // Confirming pauses the club and removes it from directory & feed.
      await tester.tap(
        find.descendant(of: lakesideCard, matching: find.text('Pause')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pause relay'));
      await tester.pumpAndSettle();

      expect(find.text('Relay paused for Lakeside Runners'), findsOneWidget);
      expect(
        (await OrganizationService().getOrganizations()).map((o) => o.id),
        isNot(contains(1)),
      );
      expect(
        (await EventService().getEvents()).map((e) => e.id),
        isNot(contains(201)),
      );
    });

    testWidgets('resume reactivates a paused club and shows empty paused tab', (
      tester,
    ) async {
      await pumpApp(tester, const AdminOrganizationsScreen());

      await tester.tap(find.widgetWithText(ChoiceChip, 'Paused'));
      await tester.pumpAndSettle();
      expect(find.text('Leman Triathlon Club'), findsOneWidget);

      await tester.tap(find.text('Resume'));
      await tester.pumpAndSettle();

      expect(
        find.text('Relay resumed for Leman Triathlon Club'),
        findsOneWidget,
      );
      expect(find.text('No paused clubs'), findsOneWidget);
      expect(
        (await OrganizationService().getOrganizations()).map((o) => o.id),
        contains(3),
      );
    });

    testWidgets('renders without overflow at 320 px width', (tester) async {
      await pumpApp(
        tester,
        const AdminOrganizationsScreen(),
        size: const Size(640, 2400),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows error state and retries when loading fails', (
      tester,
    ) async {
      MockDataService().mockRole = 'student';
      await pumpApp(tester, const AdminOrganizationsScreen());

      expect(find.text('Forbidden'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);

      MockDataService().mockRole = 'admin';
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Lakeside Runners'), findsOneWidget);
    });
  });

  group('AdminOrganizationEditScreen', () {
    testWidgets('edits club fields, validates like #19 and updates the list', (
      tester,
    ) async {
      await pumpApp(tester, const AdminOrganizationsScreen());

      final lakesideCard = find.ancestor(
        of: find.text('Lakeside Runners'),
        matching: find.byType(OrganizationCard),
      );
      await tester.tap(
        find.descendant(of: lakesideCard, matching: find.text('Edit')),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AdminOrganizationEditScreen), findsOneWidget);
      expect(saveEnabled(tester), isTrue);

      // Invalid logo URL disables Save.
      await tester.enterText(
        field('Logo URL (optional)'),
        'http://insecure.example/logo.png',
      );
      await tester.pump();
      expect(find.text('Enter a valid https:// image URL'), findsOneWidget);
      expect(saveEnabled(tester), isFalse);

      // Valid logo URL, updated name, unlinked Strava ID and extra sport.
      await tester.enterText(field('Club name'), 'Lakeside Running Club');
      await tester.enterText(
        field('Short description'),
        'Updated lake runs for everyone.',
      );
      await tester.enterText(
        field('Logo URL (optional)'),
        'https://campusmotion.ch/lakeside.png',
      );
      await tester.enterText(field('Strava club ID (optional)'), '');
      await tester.tap(find.widgetWithText(FilterChip, 'Walk'));
      await tester.pump();
      expect(saveEnabled(tester), isTrue);

      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();

      expect(find.byType(AdminOrganizationsScreen), findsOneWidget);
      expect(find.text('Lakeside Running Club'), findsOneWidget);
      expect(find.text('Club updated'), findsOneWidget);
    });

    testWidgets('requires at least one sport and shows server 409 message', (
      tester,
    ) async {
      await pumpApp(
        tester,
        const AdminOrganizationEditScreen(organizationId: 2),
      );

      expect(find.text('Campus Road Cycling'), findsOneWidget);

      // Deselecting the only sport shows inline error and disables Save.
      await tester.tap(find.widgetWithText(FilterChip, 'Cycle'));
      await tester.pump();
      expect(find.text('Select at least one sport'), findsOneWidget);
      expect(saveEnabled(tester), isFalse);

      // Re-select Cycle and try a duplicate Strava club ID (1001 belongs to club 1).
      await tester.tap(find.widgetWithText(FilterChip, 'Cycle'));
      await tester.enterText(field('Strava club ID (optional)'), '1001');
      await tester.pump();
      expect(saveEnabled(tester), isTrue);

      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();

      expect(
        find.text('Another club already uses this Strava club id'),
        findsOneWidget,
      );
    });

    testWidgets('pauses and resumes from the edit screen', (tester) async {
      await pumpApp(
        tester,
        const AdminOrganizationEditScreen(organizationId: 1),
      );

      expect(find.text('Relay is active'), findsOneWidget);
      await tester.tap(find.text('Pause relay'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Pause relay'));
      await tester.pumpAndSettle();

      expect(find.text('Relay is paused'), findsOneWidget);
      await tester.tap(find.text('Resume relay'));
      await tester.pumpAndSettle();
      expect(find.text('Relay is active'), findsOneWidget);
    });

    testWidgets('shows error state for missing or unknown id', (tester) async {
      await pumpApp(
        tester,
        const AdminOrganizationEditScreen(
          key: ValueKey('missing'),
          organizationId: null,
        ),
      );
      expect(find.text('This club could not be found.'), findsOneWidget);

      await pumpApp(
        tester,
        const AdminOrganizationEditScreen(
          key: ValueKey('unknown'),
          organizationId: 999,
        ),
      );
      expect(find.text('Organization not found'), findsOneWidget);
    });
  });
}
