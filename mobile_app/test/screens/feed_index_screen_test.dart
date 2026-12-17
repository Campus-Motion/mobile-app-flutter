import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/intl.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/screens/app/events/details.dart';
import 'package:mobile_app/screens/app/feed/events_feed_view.dart';
import 'package:mobile_app/screens/app/feed/index.dart';
import 'package:mobile_app/screens/app/home/index.dart';
import 'package:mobile_app/screens/app/social/index.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';
import 'package:mobile_app/services/organization_service.dart';
import 'package:mobile_app/widgets/event_preview_card.dart';
import 'package:mobile_app/widgets/loading_state.dart';
import 'package:mobile_app/widgets/master_container.dart';
import 'package:mobile_app/widgets/screen_header.dart';
import 'package:mobile_app/widgets/source_badge.dart';
import 'package:mobile_app/widgets/tab_field.dart';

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
    test('returns Today, Tomorrow, and formatted intl dates including DST', () {
      final now = DateTime(2026, 6, 15, 10, 0);
      expect(formatFeedDayLabel(DateTime(2026, 6, 15, 18, 0), now), 'Today');
      expect(formatFeedDayLabel(DateTime(2026, 6, 16, 9, 0), now), 'Tomorrow');
      expect(
        formatFeedDayLabel(
          DateTime(2026, 3, 30, 8, 0),
          DateTime(2026, 3, 29, 10, 0),
        ),
        'Tomorrow',
      );
      expect(
        formatFeedDayLabel(
          DateTime(2026, 4, 1, 8, 0),
          DateTime(2026, 3, 31, 22, 0),
        ),
        'Tomorrow',
      );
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

        // The user follows no club here, so no "From your clubs" section.
        mock.requestOverride = (method, path) {
          if (method == 'GET' && path == '/events') {
            return http.Response(json.encode(payload), 200);
          }
          if (method == 'GET' && path == '/users/me/organizations') {
            return http.Response(json.encode({'data': <dynamic>[]}), 200);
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
        expect(find.byType(ScreenHeader), findsOneWidget);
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
        // Without followed clubs, every card comes from the paginated list.
        await OrganizationService().unfollow(1);

        await tester.pumpWidget(
          const MaterialApp(
            home: FeedIndexScreen(pageSize: 3),
            onGenerateRoute: AppRoutes.generateRoute,
          ),
        );
        await tester.pumpAndSettle();

        // Initial page loads 3 events with the pinned event already on page 1,
        // below the ongoing "Lunchtime Campus Loop" under "Happening now".
        expect(find.byType(EventPreviewCard), findsNWidgets(4));
        expect(find.text('Happening now'), findsOneWidget);
        expect(find.text('Sunday Long Run'), findsOneWidget);
        final firstCards = tester
            .widgetList<EventPreviewCard>(find.byType(EventPreviewCard))
            .toList();
        expect(firstCards.first.event.title, 'Lunchtime Campus Loop');
        expect(firstCards[1].event.isPinned, isTrue);

        // Scroll to trigger next pages.
        await tester.drag(find.byType(ListView), const Offset(0, -600));
        await tester.pumpAndSettle();

        final loadedCardsBeforeDetails = tester
            .widgetList<EventPreviewCard>(find.byType(EventPreviewCard))
            .toList();
        expect(loadedCardsBeforeDetails.length, greaterThan(4));

        // Opening an event from page 2 and returning preserves loaded pages.
        final secondPageTitle = loadedCardsBeforeDetails.last.event.title;
        await tester.ensureVisible(find.text(secondPageTitle));
        await tester.pumpAndSettle();
        await tester.tap(find.text(secondPageTitle));
        await tester.pumpAndSettle();
        expect(find.byType(EventDetailsScreen), findsOneWidget);

        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(find.text(secondPageTitle), findsOneWidget);
        expect(
          tester
              .widgetList<EventPreviewCard>(find.byType(EventPreviewCard))
              .length,
          greaterThan(4),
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
        expect(ids.length, 4);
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

      final seeAllButton = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'See all events'),
      );
      expect(
        seeAllButton.style?.foregroundColor?.resolve(<WidgetState>{}),
        AppColors.primaryDark,
      );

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

      final tabBar = tester.widget<TabBar>(find.byType(TabBar));
      expect(tabBar.labelColor, TabField.tabBarLabelColor);
      expect(find.text('Feed'), findsOneWidget);
      expect(find.byType(EventsFeedView), findsOneWidget);
      expect(find.text('Sunday Long Run'), findsOneWidget);
    });

    testWidgets(
      'failed refresh keeps the previous pagination threshold and clears superseded load-more state',
      (tester) async {
        usePhoneViewport(tester);
        ApiService.mockMode = false;

        final t0 = DateTime(2026, 6, 15, 10, 0);
        var currentNow = t0;
        final recordedAfterByOffset = <String, List<String?>>{};
        Completer<http.Response>? firstPage2Completer;
        var failNextRefresh = false;
        var page2Calls = 0;

        Map<String, dynamic> eventJson(int id, String title, DateTime start) =>
            {
              'id': id,
              'title': title,
              'body': 'Event body',
              'start_time': start.toUtc().toIso8601String(),
              'end_time': start
                  .add(const Duration(hours: 1))
                  .toUtc()
                  .toIso8601String(),
              'participant_count': 3,
              'created_at': t0.toUtc().toIso8601String(),
            };

        final client = MockClient((request) async {
          if (request.url.path != '/events') {
            return http.Response('{}', 404);
          }
          final offset = request.url.queryParameters['offset'] ?? '0';
          final after = request.url.queryParameters['after'];
          recordedAfterByOffset.putIfAbsent(offset, () => []).add(after);

          if (offset == '0') {
            if (failNextRefresh) {
              failNextRefresh = false;
              return http.Response('{"message":"Unavailable"}', 400);
            }
            return http.Response(
              json.encode({
                'data': [
                  eventJson(1, 'Event A', DateTime(2026, 6, 15, 11, 0)),
                  eventJson(2, 'Event B', DateTime(2026, 6, 15, 12, 0)),
                ],
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }

          page2Calls++;
          if (page2Calls == 1) {
            firstPage2Completer = Completer<http.Response>();
            return firstPage2Completer!.future;
          }
          return http.Response(
            json.encode({
              'data': [eventJson(3, 'Event C', DateTime(2026, 6, 15, 13, 0))],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        });

        await http.runWithClient(() async {
          await tester.pumpWidget(
            MaterialApp(
              home: FeedIndexScreen(pageSize: 2, nowProvider: () => currentNow),
              onGenerateRoute: AppRoutes.generateRoute,
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('Event A'), findsOneWidget);
          expect(find.text('Event B'), findsOneWidget);

          // Trigger page 2 and keep it in flight.
          await tester.drag(find.byType(ListView), const Offset(0, -600));
          await tester.pump();
          expect(page2Calls, 1);
          expect(find.byType(LoadingState), findsOneWidget);

          // Start a refresh at a later timestamp that fails while page 2 is pending.
          currentNow = t0.add(const Duration(minutes: 5));
          failNextRefresh = true;
          final refreshIndicator = tester.widget<RefreshIndicator>(
            find.byType(RefreshIndicator),
          );
          await refreshIndicator.onRefresh();
          await tester.pumpAndSettle();

          // Complete the superseded page 2 response late; it must be ignored.
          firstPage2Completer!.complete(
            http.Response(
              json.encode({
                'data': [
                  eventJson(99, 'Stale Event', DateTime(2026, 6, 15, 14, 0)),
                ],
              }),
              200,
              headers: {'content-type': 'application/json'},
            ),
          );
          await tester.pumpAndSettle();

          // Footer spinner is cleared, stale event ignored, and pagination resumes
          // using the original t0 threshold instead of the failed refresh time.
          expect(find.byType(LoadingState), findsNothing);
          expect(find.text('Stale Event'), findsNothing);
          expect(find.text('Event A'), findsOneWidget);

          await tester.drag(find.byType(ListView), const Offset(0, -600));
          await tester.pumpAndSettle();

          expect(find.text('Event C'), findsOneWidget);
          expect(
            recordedAfterByOffset['2']?.last,
            t0.toUtc().toIso8601String(),
          );
        }, () => client);
      },
    );

    testWidgets(
      'hides events whose start time has passed on rebuild without altering loaded offset',
      (tester) async {
        usePhoneViewport(tester);

        var currentNow = DateTime(2026, 6, 15, 10, 0);
        final payload = {
          'data': [
            {
              'id': 601,
              'title': 'Starting Soon Pinned',
              'body': 'Pinned run',
              'start_time': DateTime(
                2026,
                6,
                15,
                10,
                5,
              ).toUtc().toIso8601String(),
              'end_time': DateTime(
                2026,
                6,
                15,
                11,
                5,
              ).toUtc().toIso8601String(),
              'participant_count': 2,
              'created_at': currentNow.toUtc().toIso8601String(),
              'is_pinned': true,
            },
            {
              'id': 602,
              'title': 'Later Evening Run',
              'body': 'Evening run',
              'start_time': DateTime(
                2026,
                6,
                15,
                18,
                0,
              ).toUtc().toIso8601String(),
              'end_time': DateTime(
                2026,
                6,
                15,
                19,
                0,
              ).toUtc().toIso8601String(),
              'participant_count': 4,
              'created_at': currentNow.toUtc().toIso8601String(),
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

        late StateSetter rebuildHost;
        await tester.pumpWidget(
          MaterialApp(
            home: StatefulBuilder(
              builder: (context, setState) {
                rebuildHost = setState;
                return FeedIndexScreen(nowProvider: () => currentNow);
              },
            ),
            onGenerateRoute: AppRoutes.generateRoute,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Starting Soon Pinned'), findsOneWidget);
        expect(find.text('Later Evening Run'), findsOneWidget);

        // Advance the clock past the pinned event and rebuild without refetching.
        currentNow = DateTime(2026, 6, 15, 10, 10);
        rebuildHost(() {});
        await tester.pump();

        expect(find.text('Starting Soon Pinned'), findsNothing);
        expect(find.text('Pinned'), findsNothing);
        expect(find.text('Later Evening Run'), findsOneWidget);

        // Advance past all loaded events -> empty state shown.
        currentNow = DateTime(2026, 6, 15, 19, 0);
        rebuildHost(() {});
        await tester.pump();

        expect(find.text('Later Evening Run'), findsNothing);
        expect(find.text('No upcoming events'), findsOneWidget);
      },
    );

    testWidgets(
      'keeps pagination available when all loaded page-1 events expire while more pages remain',
      (tester) async {
        usePhoneViewport(tester);
        ApiService.mockMode = false;

        final t0 = DateTime(2026, 6, 15, 10, 0);
        var currentNow = t0;
        String? page2AfterParam;

        Map<String, dynamic> eventJson(int id, String title, DateTime start) =>
            {
              'id': id,
              'title': title,
              'body': 'Event body',
              'start_time': start.toUtc().toIso8601String(),
              'end_time': start
                  .add(const Duration(hours: 1))
                  .toUtc()
                  .toIso8601String(),
              'participant_count': 3,
              'created_at': t0.toUtc().toIso8601String(),
            };

        final client = MockClient((request) async {
          if (request.url.path != '/events') {
            return http.Response('{}', 404);
          }
          final offset = request.url.queryParameters['offset'] ?? '0';
          if (offset == '0') {
            return http.Response(
              json.encode({
                'data': [
                  eventJson(1, 'Early Run 1', DateTime(2026, 6, 15, 10, 5)),
                  eventJson(2, 'Early Run 2', DateTime(2026, 6, 15, 10, 10)),
                ],
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          page2AfterParam = request.url.queryParameters['after'];
          return http.Response(
            json.encode({
              'data': [
                eventJson(3, 'Afternoon Ride', DateTime(2026, 6, 15, 16, 0)),
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        });

        await http.runWithClient(() async {
          late StateSetter rebuildHost;
          await tester.pumpWidget(
            MaterialApp(
              home: StatefulBuilder(
                builder: (context, setState) {
                  rebuildHost = setState;
                  return FeedIndexScreen(
                    pageSize: 2,
                    nowProvider: () => currentNow,
                  );
                },
              ),
              onGenerateRoute: AppRoutes.generateRoute,
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('Early Run 1'), findsOneWidget);
          expect(find.text('Early Run 2'), findsOneWidget);

          // Both page-1 events expire while page 2 still exists (_hasMore == true).
          currentNow = DateTime(2026, 6, 15, 10, 15);
          rebuildHost(() {});
          await tester.pump();

          expect(find.text('No upcoming events'), findsNothing);
          expect(find.text('Load more events'), findsOneWidget);

          // Scrolling still loads page 2 with the preserved threshold.
          await tester.drag(find.byType(ListView), const Offset(0, -600));
          await tester.pumpAndSettle();

          expect(find.text('Afternoon Ride'), findsOneWidget);
          expect(page2AfterParam, t0.toUtc().toIso8601String());
        }, () => client);
      },
    );
  });
}
