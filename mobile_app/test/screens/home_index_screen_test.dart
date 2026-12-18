import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/screens/app/home/index.dart';
import 'package:mobile_app/screens/app/events/details.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/event_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';
import 'package:mobile_app/widgets/master_container.dart';
import 'package:mobile_app/widgets/news_article_sheet.dart';
import 'package:mobile_app/widgets/news_card.dart';

void main() {
  setUp(() {
    ApiService.mockMode = true;
  });

  tearDown(() {
    ApiService.mockMode = false;
    MockDataService().requestOverride = null;
  });

  void configureViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  Future<void> pumpHome(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: const HomeIndexScreen(),
        onGenerateRoute: AppRoutes.generateRoute,
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'HomeIndexScreen shows the week figures and opens the next event',
    (tester) async {
      configureViewport(tester);
      // The demo user starts as a participant of the next event: leave it
      // so that Home offers Join.
      await tester.runAsync(() => EventService().leaveEvent(101));
      await pumpHome(tester);

      expect(find.text('This week on campus'), findsOneWidget);
      expect(find.text('km of routes'), findsOneWidget);
      expect(find.text('8 going'), findsOneWidget);

      // The next card shows the soonest event, not the pinned one.
      final cardTitle = tester.getTopLeft(find.text('Sunset Lake Trail Run'));
      final joinButton = tester.getTopLeft(find.text('Join'));
      expect(cardTitle.dy, lessThan(joinButton.dy));
      expect((joinButton.dy - cardTitle.dy), lessThan(160));
      expect(find.text('TO START'), findsOneWidget);

      // The figure is the first text in the column above its label.
      int figure(String label) {
        final column = find
            .ancestor(of: find.text(label), matching: find.byType(Column))
            .first;
        final text = tester
            .widgetList<Text>(
              find.descendant(of: column, matching: find.byType(Text)),
            )
            .first;
        return int.parse(text.data!);
      }

      final signUpsBefore = figure('sign-ups');

      // Joining from Home turns the button into the joined pill, and both
      // the card's count and the week's sign-ups include the user.
      await tester.tap(find.text('Join'));
      await tester.pumpAndSettle();
      expect(find.text('You are in'), findsOneWidget);
      expect(find.text('Join'), findsNothing);
      expect(find.text('9 going'), findsOneWidget);
      expect(figure('sign-ups'), signUpsBefore + 1);

      await tester.tap(find.text('Sunset Lake Trail Run'));
      await tester.pumpAndSettle();
      expect(find.byType(EventDetailsScreen), findsOneWidget);
    },
  );

  testWidgets('HomeIndexScreen picks up a join made elsewhere on refresh', (
    tester,
  ) async {
    configureViewport(tester);
    // Signed in, so Home can tell that the participant list includes the user.
    await tester.runAsync(
      () => AuthService().login('robin.doe@epfl.ch', 'password123'),
    );
    addTearDown(() => AuthService().logout());
    await tester.runAsync(() => EventService().leaveEvent(101));
    await pumpHome(tester);
    expect(find.text('Join'), findsOneWidget);

    await tester.runAsync(() => EventService().joinEvent(101));
    final refreshIndicator = tester.widget<RefreshIndicator>(
      find.byType(RefreshIndicator),
    );
    await refreshIndicator.onRefresh();
    await tester.pumpAndSettle();

    expect(find.text('You are in'), findsOneWidget);
    expect(find.text('Join'), findsNothing);
  });

  testWidgets(
    'HomeIndexScreen shows the rate-limit message on events and news',
    (tester) async {
      configureViewport(tester);
      const message = 'Too many requests. Wait a minute and try again.';
      MockDataService().requestOverride = (method, path) =>
          path.startsWith('/events') || path.startsWith('/news')
          ? http.Response(json.encode({'message': message}), 429)
          : null;
      await pumpHome(tester);

      expect(find.text(message), findsNWidgets(2));
    },
  );

  testWidgets('HomeIndexScreen shows an error card when events fail', (
    tester,
  ) async {
    configureViewport(tester);
    MockDataService().requestOverride = (method, path) =>
        path.startsWith('/events') ? http.Response('{}', 500) : null;
    await pumpHome(tester);

    expect(
      find.text('Could not load events. Please try again.'),
      findsOneWidget,
    );
    expect(find.text('Join'), findsNothing);
    // No made-up zeroes above the error.
    expect(find.text('km of routes'), findsNothing);
    expect(find.text('More events'), findsNothing);

    MockDataService().requestOverride = null;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Join'), findsOneWidget);
  });

  testWidgets(
    'HomeIndexScreen loads upcoming events and excludes past events after refresh',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: const HomeIndexScreen(),
          onGenerateRoute: AppRoutes.generateRoute,
        ),
      );

      await tester.pumpAndSettle();

      // Check that upcoming event is visible and past event is excluded on initial load
      expect(find.text('Sunset Lake Trail Run'), findsOneWidget);
      expect(find.text('Past Campus Welcome Run'), findsNothing);

      // Trigger pull-to-refresh
      final refreshIndicator = tester.widget<RefreshIndicator>(
        find.byType(RefreshIndicator),
      );
      await refreshIndicator.onRefresh();
      await tester.pumpAndSettle();

      // Check that after pull-to-refresh, past event is still excluded and upcoming event is shown
      expect(find.text('Sunset Lake Trail Run'), findsOneWidget);
      expect(find.text('Past Campus Welcome Run'), findsNothing);
    },
  );

  testWidgets(
    'HomeIndexScreen truncates news cards and opens full article bottom sheet on tap',
    (tester) async {
      tester.view.physicalSize = const Size(1400, 2000);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: const HomeIndexScreen(),
          onGenerateRoute: AppRoutes.generateRoute,
        ),
      );
      await tester.pumpAndSettle();

      final cards = tester.widgetList<NewsCard>(find.byType(NewsCard)).toList();
      expect(cards, isNotEmpty);
      for (final card in cards) {
        expect(card.maxBodyLines, 4);
        expect(card.onTap, isNotNull);
      }
      expect(find.text('Read more'), findsNWidgets(cards.length));

      // Tap the first news card to open the full article modal bottom sheet.
      await tester.ensureVisible(find.byType(NewsCard).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(NewsCard).first);
      await tester.pumpAndSettle();

      expect(find.byType(NewsArticleSheet), findsOneWidget);
      expect(find.byTooltip('Close'), findsOneWidget);

      // Verify the sheet is constrained to the 450 px column width on wide screens.
      final sheetSize = tester.getSize(find.byType(NewsArticleSheet));
      expect(sheetSize.width, lessThanOrEqualTo(MasterContainer.maxWidth));

      // Verify full body inside the sheet has no line cap.
      final sheetBody = tester.widget<Text>(
        find.descendant(
          of: find.byType(NewsArticleSheet),
          matching: find.text(cards.first.item.body),
        ),
      );
      expect(sheetBody.maxLines, isNull);
      expect(sheetBody.overflow, isNull);

      // Close via the Close button and verify clean return to Home.
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(NewsArticleSheet), findsNothing);
      expect(find.text('Latest news'), findsOneWidget);

      // Reopen and dismiss via tapping outside (barrier) to verify clean return.
      await tester.tap(find.byType(NewsCard).first);
      await tester.pumpAndSettle();
      expect(find.byType(NewsArticleSheet), findsOneWidget);

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.byType(NewsArticleSheet), findsNothing);
      expect(find.text('Latest news'), findsOneWidget);
    },
  );
}
