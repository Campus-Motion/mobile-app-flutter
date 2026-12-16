import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/screens/app/feed/index.dart';
import 'package:mobile_app/screens/app/social/index.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';
import 'package:mobile_app/services/organization_service.dart';
import 'package:mobile_app/widgets/event_preview_card.dart';

// In the default mock data the demo user follows Lakeside Runners
// (organization 1), which relays "Thursday Lake Run" (tomorrow) and the
// pinned "Sunday Long Run".
void main() {
  final mock = MockDataService();

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    ApiService.mockMode = true;
    mock
      ..requestOverride = null
      ..resetMockOrganizations();
    await AuthService().enterDemoMode();
  });

  tearDown(() async {
    mock.requestOverride = null;
    mock.rejectFollowedOnly = false;
    mock.resetMockOrganizations();
    await AuthService().logout();
    ApiService.mockMode = false;
  });

  void useTallViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 6000);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  List<EventPreviewCard> cards(WidgetTester tester) => tester
      .widgetList<EventPreviewCard>(find.byType(EventPreviewCard))
      .toList();

  Future<void> pumpFeed(WidgetTester tester, {int? pageSize}) async {
    await tester.pumpWidget(
      MaterialApp(
        home: pageSize == null
            ? const FeedIndexScreen()
            : FeedIndexScreen(pageSize: pageSize),
        onGenerateRoute: AppRoutes.generateRoute,
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'an event that started but has not ended is listed and can be joined',
    (tester) async {
      useTallViewport(tester);
      await pumpFeed(tester);

      final headerTop = tester.getTopLeft(find.text('Happening now')).dy;
      final ongoing = find.text('Lunchtime Campus Loop');
      expect(tester.getTopLeft(ongoing).dy, greaterThan(headerTop));

      await tester.tap(ongoing);
      await tester.pumpAndSettle();
      expect(find.text('Join Event'), findsOneWidget);
    },
  );

  testWidgets(
    'following a club shows its events first, without repeating them below',
    (tester) async {
      useTallViewport(tester);
      await pumpFeed(tester);

      expect(find.text('From your clubs'), findsOneWidget);
      expect(find.text('All upcoming events'), findsOneWidget);

      final clubEventTop = tester.getTopLeft(find.text('Thursday Lake Run')).dy;
      final allEventsTop = tester
          .getTopLeft(find.text('All upcoming events'))
          .dy;
      expect(clubEventTop, lessThan(allEventsTop));

      final ids = cards(tester).map((c) => c.event.id).toList();
      expect(ids.toSet().length, ids.length);
      // The pinned event stays in the Pinned group, not in the club section.
      expect(find.text('Pinned'), findsOneWidget);
      expect(find.text('Sunday Long Run'), findsOneWidget);
    },
  );

  testWidgets(
    'Following only chip lists only followed clubs and keeps infinite scroll',
    (tester) async {
      useTallViewport(tester);
      await pumpFeed(tester, pageSize: 1);

      await tester.tap(find.text('Following only'));
      await tester.pumpAndSettle();

      expect(find.text('From your clubs'), findsNothing);
      // A page of one event fills nothing, so the next pages load as well.
      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pumpAndSettle();

      final loaded = cards(tester);
      expect(loaded.length, greaterThan(1));
      expect(loaded.every((c) => c.event.organization?.id == 1), isTrue);
      expect(find.text('Sunset Lake Trail Run'), findsNothing);
    },
  );

  testWidgets(
    'following no club hides the section and the chip offers the Clubs tab',
    (tester) async {
      useTallViewport(tester);
      await OrganizationService().unfollow(1);

      await tester.pumpWidget(
        const MaterialApp(
          home: SocialIndexScreen(),
          onGenerateRoute: AppRoutes.generateRoute,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('From your clubs'), findsNothing);

      await tester.tap(find.text('Following only'));
      await tester.pumpAndSettle();

      expect(find.text('You do not follow any club yet'), findsOneWidget);

      await tester.tap(find.text('Browse clubs'));
      await tester.pumpAndSettle();

      expect(find.text('Add your club'), findsOneWidget);
    },
  );

  testWidgets(
    'feed loads when the backend rejects followed_only and no club is followed',
    (tester) async {
      useTallViewport(tester);
      mock.rejectFollowedOnly = true;
      mock.requestOverride = (method, path) =>
          path == '/users/me/organizations' ? http.Response('{}', 404) : null;
      await pumpFeed(tester);

      expect(find.text('Could not load events'), findsNothing);
      expect(find.text('From your clubs'), findsNothing);
      expect(cards(tester), isNotEmpty);

      // The chip shows the empty state locally instead of a failing request.
      await tester.tap(find.text('Following only'));
      await tester.pumpAndSettle();
      expect(find.text('You do not follow any club yet'), findsOneWidget);
    },
  );

  testWidgets('a failing club section leaves the rest of the feed', (
    tester,
  ) async {
    useTallViewport(tester);
    mock.rejectFollowedOnly = true;
    await pumpFeed(tester);

    expect(find.textContaining('Could not load events'), findsNothing);
    expect(find.text('From your clubs'), findsNothing);
    expect(cards(tester), isNotEmpty);
  });

  testWidgets('a club followed after loading appears on the next refresh', (
    tester,
  ) async {
    useTallViewport(tester);
    await OrganizationService().unfollow(1);
    await pumpFeed(tester);
    expect(find.text('From your clubs'), findsNothing);

    await OrganizationService().follow(1);
    final refreshIndicator = tester.widget<RefreshIndicator>(
      find.byType(RefreshIndicator),
    );
    await refreshIndicator.onRefresh();
    await tester.pumpAndSettle();

    expect(find.text('From your clubs'), findsOneWidget);
  });
}
