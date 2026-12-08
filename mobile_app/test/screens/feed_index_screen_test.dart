import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/screens/app/events/details.dart';
import 'package:mobile_app/screens/app/feed/index.dart';
import 'package:mobile_app/screens/app/home/index.dart';
import 'package:mobile_app/screens/app/social/index.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';
import 'package:mobile_app/widgets/event_preview_card.dart';
import 'package:mobile_app/widgets/master_container.dart';
import 'package:mobile_app/widgets/source_badge.dart';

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
    mock.resetMockOrganizations();
    await AuthService().logout();
    ApiService.mockMode = false;
  });

  void usePhoneViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  group('formatFeedDayLabel', () {
    test('returns Today, Tomorrow, and formatted intl dates', () {
      final now = DateTime(2026, 6, 15, 10, 0);
      expect(formatFeedDayLabel(DateTime(2026, 6, 15, 18, 0), now), 'Today');
      expect(formatFeedDayLabel(DateTime(2026, 6, 16, 9, 0), now), 'Tomorrow');
      expect(
        formatFeedDayLabel(DateTime(2026, 6, 19, 14, 0), now),
        DateFormat('EEEE, MMM d').format(DateTime(2026, 6, 19)),
      );
      expect(
        formatFeedDayLabel(DateTime(2027, 1, 5, 14, 0), now),
        DateFormat('EEEE, MMM d, yyyy').format(DateTime(2027, 1, 5)),
      );
    });
  });

  group('FeedIndexScreen', () {
    testWidgets(
      'renders inside MasterContainer with pinned events first, day groups, and Strava badges',
      (tester) async {
        usePhoneViewport(tester);

        final fixedNow = DateTime(2026, 6, 15, 10, 0);
        final futureDay = DateTime(2026, 6, 19, 18, 0);
        final payload = {
          'data': [
            {
              'id': 501,
              'title': 'Past Run Excluded',
              'body': 'Old run',
              'start_time': fixedNow
                  .subtract(const Duration(hours: 2))
                  .toUtc()
                  .toIso8601String(),
              'end_time': fixedNow
                  .subtract(const Duration(hours: 1))
                  .toUtc()
                  .toIso8601String(),
              'participant_count': 4,
              'created_at': fixedNow.toUtc().toIso8601String(),
            },
            {
              'id': 502,
              'title': 'Campus Noon Jog',
              'body': 'Lunch jog',
              'start_time': DateTime(
                2026,
                6,
                15,
                12,
                30,
              ).toUtc().toIso8601String(),
              'end_time': DateTime(
                2026,
                6,
                15,
                13,
                30,
              ).toUtc().toIso8601String(),
              'participant_count': 8,
              'created_at': fixedNow.toUtc().toIso8601String(),
              'source': 'campus_motion',
            },
            {
              'id': 503,
              'title': 'Thursday Lake Run',
              'body': 'Club run',
              'start_time': DateTime(
                2026,
                6,
                16,
                18,
                0,
              ).toUtc().toIso8601String(),
              'end_time': DateTime(
                2026,
                6,
                16,
                19,
                0,
              ).toUtc().toIso8601String(),
              'participant_count': 0,
              'created_at': fixedNow.toUtc().toIso8601String(),
              'source': 'strava',
              'organization': {
                'id': 1,
                'name': 'Lakeside Runners',
                'logo_url': null,
              },
              'is_pinned': false,
            },
            {
              'id': 504,
              'title': 'Sunday Long Run',
              'body': 'Pinned long run',
              'start_time': futureDay.toUtc().toIso8601String(),
              'end_time': futureDay
                  .add(const Duration(hours: 2))
                  .toUtc()
                  .toIso8601String(),
              'participant_count': 0,
              'created_at': fixedNow.toUtc().toIso8601String(),
              'source': 'strava',
              'organization': {
                'id': 1,
                'name': 'Lakeside Runners',
                'logo_url': null,
              },
              'is_pinned': true,
            },
            {
              'id': 505,
              'title': 'Friday Lake Ride',
              'body': 'Group ride',
              'start_time': futureDay.toUtc().toIso8601String(),
              'end_time': futureDay
                  .add(const Duration(hours: 2))
                  .toUtc()
                  .toIso8601String(),
              'participant_count': 5,
              'created_at': fixedNow.toUtc().toIso8601String(),
              'source': 'strava',
              'organization': {
                'id': 2,
                'name': 'Campus Road Cycling',
                'logo_url': null,
              },
              'is_pinned': false,
            },
          ],
        };

        mock.requestOverride = (method, path) {
          if (method == 'GET' && path == '/events') {
            return http.Response(json.encode(payload), 200);
          }
          return null;
        };

        await tester.pumpWidget(
          MaterialApp(
            home: FeedIndexScreen(nowProvider: () => fixedNow),
            onGenerateRoute: AppRoutes.generateRoute,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(MasterContainer), findsOneWidget);
        expect(find.text('Past Run Excluded'), findsNothing);
        expect(find.text('Pinned'), findsOneWidget);
        expect(find.text('Today'), findsOneWidget);
        expect(find.text('Tomorrow'), findsOneWidget);
        expect(
          find.text(DateFormat('EEEE, MMM d').format(futureDay)),
          findsOneWidget,
        );

        // Pinned event comes above Today's event.
        final pinnedTop = tester.getTopLeft(find.text('Sunday Long Run')).dy;
        final todayTop = tester.getTopLeft(find.text('Campus Noon Jog')).dy;
        expect(pinnedTop, lessThan(todayTop));

        // Strava badge and organization names are shown.
        expect(find.byType(SourceBadge), findsWidgets);
        expect(find.text('via Strava'), findsWidgets);
        expect(find.text('Lakeside Runners'), findsWidgets);
        expect(find.text('Campus Motion'), findsOneWidget);
        expect(find.byIcon(Icons.push_pin), findsWidgets);
      },
    );

    testWidgets(
      'works in default mock mode with Campus Motion and Strava events and opens details on tap',
      (tester) async {
        usePhoneViewport(tester);

        await tester.pumpWidget(
          const MaterialApp(
            home: FeedIndexScreen(),
            onGenerateRoute: AppRoutes.generateRoute,
          ),
        );
        await tester.pumpAndSettle();

        // Past mock events are excluded.
        expect(find.text('Past Campus Welcome Run'), findsNothing);
        // Pinned Strava event comes first, and Campus Motion event is present.
        expect(find.text('Sunday Long Run'), findsOneWidget);
        expect(find.text('Sunset Lake Trail Run'), findsOneWidget);
        expect(find.text('via Strava'), findsWidgets);

        await tester.tap(find.text('Sunset Lake Trail Run'));
        await tester.pumpAndSettle();
        expect(find.byType(EventDetailsScreen), findsOneWidget);
      },
    );

    testWidgets(
      'paginates near the end of the list and avoids duplicates on refresh',
      (tester) async {
        usePhoneViewport(tester);

        await tester.pumpWidget(
          const MaterialApp(
            home: FeedIndexScreen(pageSize: 3),
            onGenerateRoute: AppRoutes.generateRoute,
          ),
        );
        await tester.pumpAndSettle();

        // Initial page loads 3 events out of the 7 upcoming mock events.
        expect(find.byType(EventPreviewCard), findsNWidgets(3));

        // Scroll to trigger next pages.
        await tester.drag(find.byType(ListView), const Offset(0, -600));
        await tester.pumpAndSettle();

        expect(
          tester
              .widgetList<EventPreviewCard>(find.byType(EventPreviewCard))
              .length,
          greaterThan(3),
        );

        // Pull to refresh resets to the first page with no duplicates.
        final refreshIndicator = tester.widget<RefreshIndicator>(
          find.byType(RefreshIndicator),
        );
        await refreshIndicator.onRefresh();
        await tester.pumpAndSettle();

        final cardsAfterRefresh = tester
            .widgetList<EventPreviewCard>(find.byType(EventPreviewCard))
            .toList();
        final ids = cardsAfterRefresh.map((c) => c.event.id).toList();
        expect(ids.length, 3);
        expect(ids.toSet().length, ids.length);
      },
    );

    testWidgets('shows empty state when no upcoming events exist', (
      tester,
    ) async {
      usePhoneViewport(tester);
      mock.requestOverride = (method, path) {
        if (method == 'GET' && path == '/events') {
          return http.Response(json.encode({'data': []}), 200);
        }
        return null;
      };

      await tester.pumpWidget(
        const MaterialApp(
          home: FeedIndexScreen(),
          onGenerateRoute: AppRoutes.generateRoute,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No upcoming events'), findsOneWidget);
    });

    testWidgets('shows error state and retries successfully', (tester) async {
      usePhoneViewport(tester);
      var shouldFail = true;
      mock.requestOverride = (method, path) {
        if (method == 'GET' && path == '/events' && shouldFail) {
          return http.Response(json.encode({'message': 'Server error'}), 500);
        }
        return null;
      };

      await tester.pumpWidget(
        const MaterialApp(
          home: FeedIndexScreen(),
          onGenerateRoute: AppRoutes.generateRoute,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Retry'), findsOneWidget);

      shouldFail = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.text('Sunset Lake Trail Run'), findsOneWidget);
    });

    testWidgets('Home "See all events" link navigates to FeedIndexScreen', (
      tester,
    ) async {
      usePhoneViewport(tester);

      await tester.pumpWidget(
        const MaterialApp(
          home: HomeIndexScreen(),
          onGenerateRoute: AppRoutes.generateRoute,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('See all events'));
      await tester.pumpAndSettle();

      expect(find.byType(FeedIndexScreen), findsOneWidget);
      expect(find.text('Events Feed'), findsOneWidget);
    });

    testWidgets('Social screen opens on the Feed tab with upcoming events', (
      tester,
    ) async {
      usePhoneViewport(tester);

      await tester.pumpWidget(
        const MaterialApp(
          home: SocialIndexScreen(),
          onGenerateRoute: AppRoutes.generateRoute,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Feed'), findsOneWidget);
      expect(find.byType(EventsFeedView), findsOneWidget);
      expect(find.text('Sunday Long Run'), findsOneWidget);
    });
  });
}
