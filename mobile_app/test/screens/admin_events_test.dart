import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/screens/app/admin/events.dart';
import 'package:mobile_app/screens/app/admin/index.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/event_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';
import 'package:mobile_app/widgets/event_preview_card.dart';
import 'package:mobile_app/widgets/status_badge.dart';

void main() {
  void signInAs(String role) {
    setUp(() async {
      ApiService.mockMode = true;
      MockDataService()
        ..requestOverride = null
        ..mockRole = role
        ..setMockUserProfile(userId: 1)
        ..resetMockOrganizations();
      await AuthService().enterDemoMode();
    });
    tearDown(() {
      MockDataService()
        ..requestOverride = null
        ..mockRole = 'student'
        ..resetMockOrganizations();
      ApiService.mockMode = false;
    });
  }

  Future<void> pumpRoute(WidgetTester tester, String route) async {
    tester.view.physicalSize = const Size(900, 4000);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(
      MaterialApp(
        initialRoute: route,
        onGenerateRoute: AppRoutes.generateRoute,
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder card(String title) => find.ancestor(
    of: find.text(title),
    matching: find.byType(EventPreviewCard),
  );

  Finder inCard(String title, String text) =>
      find.descendant(of: card(title), matching: find.text(text));

  group('as an admin', () {
    signInAs('admin');

    testWidgets('the admin hub links to Relayed events', (tester) async {
      await pumpRoute(tester, AppRoutes.admin);
      expect(find.byType(AdminIndexScreen), findsOneWidget);

      await tester.tap(find.text('Relayed events'));
      await tester.pumpAndSettle();
      expect(find.byType(AdminEventsScreen), findsOneWidget);
    });

    testWidgets('lists upcoming events with hidden and pinned badges', (
      tester,
    ) async {
      await pumpRoute(tester, AppRoutes.adminEvents);

      expect(find.byType(EventPreviewCard), findsNWidgets(6));
      expect(
        find.descendant(
          of: card('Track Session (cancelled)'),
          matching: find.widgetWithText(StatusBadge, 'Hidden'),
        ),
        findsOneWidget,
      );
      expect(inCard('Track Session (cancelled)', 'Unhide'), findsOneWidget);
      expect(
        find.descendant(
          of: card('Sunday Long Run'),
          matching: find.widgetWithText(StatusBadge, 'Pinned'),
        ),
        findsOneWidget,
      );
      expect(inCard('Sunday Long Run', 'Unpin'), findsOneWidget);
    });

    testWidgets('hiding an event removes it from the feed', (tester) async {
      await pumpRoute(tester, AppRoutes.adminEvents);

      await tester.tap(inCard('Thursday Lake Run', 'Hide'));
      await tester.pumpAndSettle();

      expect(
        find.text('Thursday Lake Run is hidden from the feed'),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: card('Thursday Lake Run'),
          matching: find.widgetWithText(StatusBadge, 'Hidden'),
        ),
        findsOneWidget,
      );
      expect(inCard('Thursday Lake Run', 'Unhide'), findsOneWidget);
      final feed = await tester.runAsync(() => EventService().getEvents());
      expect(feed!.map((e) => e.title), isNot(contains('Thursday Lake Run')));

      await tester.tap(inCard('Thursday Lake Run', 'Unhide'));
      await tester.pumpAndSettle();
      expect(inCard('Thursday Lake Run', 'Hide'), findsOneWidget);
    });

    testWidgets('pins and unpins an event', (tester) async {
      await pumpRoute(tester, AppRoutes.adminEvents);

      await tester.tap(inCard('Evening Spin to Morges', 'Pin'));
      await tester.pumpAndSettle();
      expect(
        find.text('Evening Spin to Morges is pinned to the feed'),
        findsOneWidget,
      );
      expect(inCard('Evening Spin to Morges', 'Unpin'), findsOneWidget);
      final feed = await tester.runAsync(() => EventService().getEvents());
      expect(
        feed!.firstWhere((e) => e.title == 'Evening Spin to Morges').isPinned,
        isTrue,
      );

      await tester.tap(inCard('Evening Spin to Morges', 'Unpin'));
      await tester.pumpAndSettle();
      expect(inCard('Evening Spin to Morges', 'Pin'), findsOneWidget);
    });

    testWidgets('filters by club and source', (tester) async {
      await pumpRoute(tester, AppRoutes.adminEvents);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Campus Road Cycling'));
      await tester.pumpAndSettle();
      expect(find.byType(EventPreviewCard), findsNWidgets(2));
      expect(find.text('Jura Climbing Ride'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Campus Motion'));
      await tester.pumpAndSettle();
      expect(find.byType(EventPreviewCard), findsNothing);
      expect(find.text('No upcoming events'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, 'All clubs'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'All sources'));
      await tester.pumpAndSettle();
      expect(find.byType(EventPreviewCard), findsNWidgets(6));
    });

    testWidgets('shows an error and the failure of an update', (tester) async {
      MockDataService().requestOverride = (method, path) =>
          path == '/admin/events' ? http.Response('error', 500) : null;
      await pumpRoute(tester, AppRoutes.adminEvents);
      expect(find.text('Try again'), findsOneWidget);

      MockDataService().requestOverride = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.byType(EventPreviewCard), findsNWidgets(6));

      MockDataService().requestOverride = (method, path) =>
          method == 'PUT' ? http.Response('error', 500) : null;
      await tester.tap(inCard('Thursday Lake Run', 'Hide'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Could not update the event'), findsOneWidget);
      expect(inCard('Thursday Lake Run', 'Hide'), findsOneWidget);
    });
  });

  group('as a user', () {
    signInAs('student');

    testWidgets('the events route says "not authorized"', (tester) async {
      await pumpRoute(tester, AppRoutes.adminEvents);
      expect(find.byType(AdminEventsScreen), findsNothing);
      expect(
        find.text('You are not authorized to open this page.'),
        findsOneWidget,
      );
    });
  });
}
