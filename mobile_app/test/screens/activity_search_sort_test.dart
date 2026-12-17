import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/activity.dart';
import 'package:mobile_app/models/activity_type.dart';
import 'package:mobile_app/screens/app/activity/index.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';
import 'package:mobile_app/widgets/activity_card.dart';
import 'package:mobile_app/widgets/activity_type_filter_dropdown.dart';
import 'package:mobile_app/widgets/empty_state.dart';
import 'package:mobile_app/widgets/weekly_summary_card.dart';

void main() {
  void configureViewport(
    WidgetTester tester, {
    Size size = const Size(1080, 2400),
    double pixelRatio = 2.0,
  }) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = pixelRatio;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  Activity buildActivity({
    required int id,
    required String title,
    required String type,
    required DateTime createdAt,
    DateTime? startedAt,
    double? duration,
    double? distanceKm,
  }) {
    return Activity(
      id: id,
      title: title,
      type: type,
      userId: 1,
      isPublic: false,
      createdAt: createdAt,
      startedAt: startedAt,
      duration: duration,
      distanceKm: distanceKm,
    );
  }

  group('ActivityIndexScreen.filterAndSortActivities', () {
    final baseTime = DateTime(2026, 12, 1, 8, 0);
    final sampleActivities = [
      buildActivity(
        id: 1,
        title: 'Dorigny Morning Jog',
        type: 'run',
        createdAt: baseTime,
        duration: 40.0,
        distanceKm: 7.5,
      ),
      buildActivity(
        id: 2,
        title: 'Lakeside Cycling Loop',
        type: 'CYCLE',
        createdAt: baseTime.add(const Duration(days: 2)),
        duration: 65.0,
        distanceKm: 24.0,
      ),
      buildActivity(
        id: 3,
        title: 'Evening Campus Walk',
        type: 'walk',
        createdAt: baseTime.add(const Duration(days: 1)),
        startedAt: baseTime.add(const Duration(days: 3)),
        duration: 85.0,
        distanceKm: null,
      ),
      buildActivity(
        id: 4,
        title: 'Jura Ridge Hike',
        type: 'hike',
        createdAt: baseTime.add(const Duration(days: 1)),
        duration: null,
        distanceKm: 12.2,
      ),
      buildActivity(
        id: 5,
        title: 'Ouchy Pool Lap',
        type: 'swim',
        createdAt: baseTime.add(const Duration(days: 1)),
        duration: 40.0,
        distanceKm: 1.8,
      ),
    ];

    test(
      'filters case-insensitively by title without mutating source list',
      () {
        final snapshotIds = sampleActivities.map((a) => a.id).toList();

        final matches = ActivityIndexScreen.filterAndSortActivities(
          activities: sampleActivities,
          selectedTypes: ActivityType.allKeySet,
          searchQuery: '  lakeside ',
          sortOption: ActivitySortOption.newest,
        );

        expect(matches.map((a) => a.id), [2]);
        expect(sampleActivities.map((a) => a.id).toList(), snapshotIds);

        final allMatches = ActivityIndexScreen.filterAndSortActivities(
          activities: sampleActivities,
          selectedTypes: ActivityType.allKeySet,
          searchQuery: '   ',
          sortOption: ActivitySortOption.newest,
        );
        expect(allMatches.length, sampleActivities.length);
      },
    );

    test('combines type filter and title search', () {
      final matches = ActivityIndexScreen.filterAndSortActivities(
        activities: sampleActivities,
        selectedTypes: {'cycle', 'walk'},
        searchQuery: 'LOOP',
        sortOption: ActivitySortOption.newest,
      );

      expect(matches.map((a) => a.id), [2]);
    });

    test('sorts by newest using effectiveDate and breaks ties by id desc', () {
      final sorted = ActivityIndexScreen.filterAndSortActivities(
        activities: sampleActivities,
        selectedTypes: ActivityType.allKeySet,
        searchQuery: '',
        sortOption: ActivitySortOption.newest,
      );

      // id 3 has startedAt day+3, id 2 day+2, id 5 & 4 day+1 (tie -> 5 then 4), id 1 day 0.
      expect(sorted.map((a) => a.id), [3, 2, 5, 4, 1]);
    });

    test('sorts by longestDistance with null distances placed last', () {
      final sorted = ActivityIndexScreen.filterAndSortActivities(
        activities: sampleActivities,
        selectedTypes: ActivityType.allKeySet,
        searchQuery: '',
        sortOption: ActivitySortOption.longestDistance,
      );

      expect(sorted.map((a) => a.id), [2, 4, 1, 5, 3]);
    });

    test(
      'sorts by longestDuration with null durations placed last and tie-breaks by newest',
      () {
        final sorted = ActivityIndexScreen.filterAndSortActivities(
          activities: sampleActivities,
          selectedTypes: ActivityType.allKeySet,
          searchQuery: '',
          sortOption: ActivitySortOption.longestDuration,
        );

        // 85.0 (id 3), 65.0 (id 2), 40.0 (id 5 newer than id 1), null (id 4)
        expect(sorted.map((a) => a.id), [3, 2, 5, 1, 4]);
      },
    );
  });

  group('ActivityIndexScreen search and sort widget tests', () {
    setUp(() async {
      ApiService.mockMode = true;
      MockDataService().requestOverride = null;
      MockDataService().resetMockActivities();
      await AuthService().login('robin.doe@epfl.ch', 'password123');
    });

    tearDown(() async {
      MockDataService().requestOverride = null;
      MockDataService().resetMockActivities();
      await AuthService().logout();
      ApiService.mockMode = false;
    });

    List<Map<String, dynamic>> buildSeedActivities() {
      return [
        {
          'id': 10,
          'title': 'Morning Lake Jog',
          'type': 'run',
          'user_id': 1,
          'is_public': false,
          'duration': 50.0,
          'distance_km': 9.0,
          'created_at': '2026-12-01T08:00:00Z',
          'started_at': '2026-12-01T08:00:00Z',
        },
        {
          'id': 11,
          'title': 'Morges Bike Ride',
          'type': 'cycle',
          'user_id': 1,
          'is_public': false,
          'duration': 40.0,
          'distance_km': 22.5,
          'created_at': '2026-12-03T10:00:00Z',
          'started_at': '2026-12-03T10:00:00Z',
        },
        {
          'id': 12,
          'title': 'Forest Trail Hike',
          'type': 'hike',
          'user_id': 1,
          'is_public': false,
          'duration': 110.0,
          'distance_km': 14.0,
          'created_at': '2026-12-05T14:00:00Z',
          'started_at': '2026-12-05T14:00:00Z',
        },
      ];
    }

    testWidgets(
      'searches case-insensitively without extra network calls and clears via clear button',
      (tester) async {
        configureViewport(tester);
        int activitiesGetCount = 0;
        MockDataService().requestOverride = (method, path) {
          if (method == 'GET' && path.startsWith('/users/me/activities')) {
            activitiesGetCount++;
          }
          return null;
        };
        MockDataService().seedMockActivities(buildSeedActivities());

        await tester.pumpWidget(const MaterialApp(home: ActivityIndexScreen()));
        await tester.pumpAndSettle();

        expect(activitiesGetCount, 1);
        expect(find.byType(ActivityCard), findsNWidgets(3));
        expect(
          find.byKey(const ValueKey<String>('activity_search_clear_button')),
          findsNothing,
        );

        await tester.enterText(
          find.byKey(const ValueKey<String>('activity_search_field')),
          'LAKE',
        );
        await tester.pumpAndSettle();

        expect(activitiesGetCount, 1);
        expect(find.byType(WeeklySummaryCard), findsOneWidget);
        expect(find.text('Start activity'), findsOneWidget);
        expect(find.byType(ActivityCard), findsNWidgets(1));
        expect(find.text('Morning Lake Jog'), findsOneWidget);
        expect(find.text('Morges Bike Ride'), findsNothing);
        expect(find.text('Forest Trail Hike'), findsNothing);

        final clearButton = find.byKey(
          const ValueKey<String>('activity_search_clear_button'),
        );
        expect(clearButton, findsOneWidget);
        await tester.tap(clearButton);
        await tester.pumpAndSettle();

        expect(activitiesGetCount, 1);
        expect(find.byType(ActivityCard), findsNWidgets(3));
        expect(clearButton, findsNothing);
      },
    );

    testWidgets('sorts by Newest, Longest distance, and Longest duration', (
      tester,
    ) async {
      configureViewport(tester);
      MockDataService().seedMockActivities(buildSeedActivities());

      await tester.pumpWidget(const MaterialApp(home: ActivityIndexScreen()));
      await tester.pumpAndSettle();

      double topY(String title) => tester.getTopLeft(find.text(title)).dy;

      // Default is Newest: Forest Trail Hike (Dec 5) -> Morges Bike Ride (Dec 3) -> Morning Lake Jog (Dec 1).
      expect(topY('Forest Trail Hike'), lessThan(topY('Morges Bike Ride')));
      expect(topY('Morges Bike Ride'), lessThan(topY('Morning Lake Jog')));

      // Select Longest distance: Morges Bike Ride (22.5) -> Forest Trail Hike (14.0) -> Morning Lake Jog (9.0).
      await tester.tap(
        find.byKey(const ValueKey<String>('activity_sort_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(
          const ValueKey<String>('activity_sort_option_longestDistance'),
        ),
      );
      await tester.pumpAndSettle();

      expect(topY('Morges Bike Ride'), lessThan(topY('Forest Trail Hike')));
      expect(topY('Forest Trail Hike'), lessThan(topY('Morning Lake Jog')));

      // Select Longest duration: Forest Trail Hike (110) -> Morning Lake Jog (50) -> Morges Bike Ride (40).
      await tester.tap(
        find.byKey(const ValueKey<String>('activity_sort_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(
          const ValueKey<String>('activity_sort_option_longestDuration'),
        ),
      );
      await tester.pumpAndSettle();

      expect(topY('Forest Trail Hike'), lessThan(topY('Morning Lake Jog')));
      expect(topY('Morning Lake Jog'), lessThan(topY('Morges Bike Ride')));

      // Select Newest again.
      await tester.tap(
        find.byKey(const ValueKey<String>('activity_sort_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('activity_sort_option_newest')),
      );
      await tester.pumpAndSettle();

      expect(topY('Forest Trail Hike'), lessThan(topY('Morges Bike Ride')));
      expect(topY('Morges Bike Ride'), lessThan(topY('Morning Lake Jog')));
    });

    testWidgets(
      'combines search, ActivityTypeFilterDropdown, and sort, and shows EmptyState on no matches',
      (tester) async {
        configureViewport(tester);
        MockDataService().seedMockActivities([
          ...buildSeedActivities(),
          {
            'id': 13,
            'title': 'Evening Lake Run',
            'type': 'run',
            'user_id': 1,
            'is_public': false,
            'duration': 70.0,
            'distance_km': 13.5,
            'created_at': '2026-12-02T18:00:00Z',
            'started_at': '2026-12-02T18:00:00Z',
          },
          {
            'id': 14,
            'title': 'Lake Geneva Cycle',
            'type': 'cycle',
            'user_id': 1,
            'is_public': false,
            'duration': 95.0,
            'distance_km': 35.0,
            'created_at': '2026-12-04T09:00:00Z',
            'started_at': '2026-12-04T09:00:00Z',
          },
        ]);

        await tester.pumpWidget(const MaterialApp(home: ActivityIndexScreen()));
        await tester.pumpAndSettle();

        // Filter by title containing "lake" -> 3 items (2 runs, 1 cycle).
        await tester.enterText(
          find.byKey(const ValueKey<String>('activity_search_field')),
          'lake',
        );
        await tester.pumpAndSettle();
        expect(find.byType(ActivityCard), findsNWidgets(3));

        // Sort by Longest distance.
        await tester.tap(
          find.byKey(const ValueKey<String>('activity_sort_button')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(
            const ValueKey<String>('activity_sort_option_longestDistance'),
          ),
        );
        await tester.pumpAndSettle();

        // Exclude cycle via ActivityTypeFilterDropdown.
        await tester.tap(find.byType(ActivityTypeFilterDropdown));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey<String>('activity_filter_option_cycle')),
        );
        await tester.pumpAndSettle();
        // Dismiss MenuAnchor popup by tapping outside.
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();

        expect(find.byType(ActivityCard), findsNWidgets(2));
        expect(find.text('Lake Geneva Cycle'), findsNothing);
        expect(
          tester.getTopLeft(find.text('Evening Lake Run')).dy,
          lessThan(tester.getTopLeft(find.text('Morning Lake Jog')).dy),
        );

        // Now exclude run as well -> non-empty _myActivities, 0 matches -> EmptyState.
        await tester.tap(find.byType(ActivityTypeFilterDropdown));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey<String>('activity_filter_option_run')),
        );
        await tester.pumpAndSettle();
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();

        expect(find.byType(ActivityCard), findsNothing);
        expect(find.byType(EmptyState), findsOneWidget);
        expect(find.text('No matching activities'), findsOneWidget);
        expect(
          find.text(
            'No activities match your current filter. Try adjusting your search or selected types above.',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'renders cleanly without overflow on a 320px screen and disposes cleanly',
      (tester) async {
        configureViewport(tester, size: const Size(320, 640), pixelRatio: 1.0);
        MockDataService().seedMockActivities(buildSeedActivities());

        await tester.pumpWidget(const MaterialApp(home: ActivityIndexScreen()));
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey<String>('activity_sort_button')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(
            const ValueKey<String>('activity_sort_option_longestDistance'),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const ValueKey<String>('activity_search_field')),
          'Ride',
        );
        await tester.pumpAndSettle();

        expect(find.byType(ActivityCard), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Unmount screen to verify TextEditingController disposes without error.
        await tester.pumpWidget(const MaterialApp(home: SizedBox()));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'keeps matching results visible without overflow on 320x640 when keyboard is open',
      (tester) async {
        configureViewport(tester, size: const Size(320, 640), pixelRatio: 1.0);
        MockDataService().seedMockActivities(buildSeedActivities());

        await tester.pumpWidget(const MaterialApp(home: ActivityIndexScreen()));
        await tester.pumpAndSettle();

        final sortButtonSize = tester.getSize(
          find.byKey(const ValueKey<String>('activity_sort_button')),
        );
        expect(sortButtonSize.width, greaterThanOrEqualTo(48));
        expect(sortButtonSize.height, greaterThanOrEqualTo(48));

        final searchField = find.byKey(
          const ValueKey<String>('activity_search_field'),
        );
        await tester.tap(searchField);
        await tester.pumpAndSettle();

        tester.view.viewInsets = const FakeViewPadding(bottom: 260);
        addTearDown(tester.view.resetViewInsets);
        await tester.pumpAndSettle();

        await tester.enterText(searchField, 'Ride');
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(WeeklySummaryCard), findsNothing);
        expect(find.text('Start activity'), findsNothing);
        final cardFinder = find.byType(ActivityCard);
        expect(cardFinder, findsOneWidget);
        expect(find.text('Morges Bike Ride'), findsOneWidget);
        expect(tester.getTopLeft(cardFinder).dy, lessThan(380));
        expect(tester.getSize(find.byType(ListView)).height, greaterThan(0));

        // Simulate Android Back dismissing the keyboard without manually unfocusing.
        tester.view.viewInsets = FakeViewPadding.zero;
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(WeeklySummaryCard), findsOneWidget);
        expect(find.text('Start activity'), findsOneWidget);

        // Refocusing on 320x640 compacts again; tapping Clear restores controls.
        await tester.tap(searchField);
        await tester.pumpAndSettle();
        expect(find.byType(WeeklySummaryCard), findsNothing);

        await tester.tap(
          find.byKey(const ValueKey<String>('activity_search_clear_button')),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(WeeklySummaryCard), findsOneWidget);
        expect(find.text('Start activity'), findsOneWidget);
      },
    );

    testWidgets(
      'opens ActivityTypeFilterDropdown on first tap when leaving search across a rendered frame',
      (tester) async {
        configureViewport(tester, size: const Size(320, 640), pixelRatio: 1.0);
        MockDataService().seedMockActivities(buildSeedActivities());

        await tester.pumpWidget(const MaterialApp(home: ActivityIndexScreen()));
        await tester.pumpAndSettle();

        final searchField = find.byKey(
          const ValueKey<String>('activity_search_field'),
        );
        await tester.tap(searchField);
        await tester.pumpAndSettle();

        expect(find.byType(WeeklySummaryCard), findsNothing);

        final gesture = await tester.startGesture(
          tester.getCenter(find.byType(ActivityTypeFilterDropdown)),
        );
        await tester.pump();
        await gesture.up();
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(WeeklySummaryCard), findsOneWidget);
        expect(
          find.byKey(const ValueKey<String>('activity_filter_option_run')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'preserves search query, sort order, and type filter when switching tabs',
      (tester) async {
        configureViewport(tester);
        MockDataService().seedMockActivities([
          ...buildSeedActivities(),
          {
            'id': 13,
            'title': 'Early Lake Sprint',
            'type': 'run',
            'user_id': 1,
            'is_public': false,
            'duration': 20.0,
            'distance_km': 4.0,
            'created_at': '2026-12-10T08:00:00Z',
            'started_at': '2026-12-10T08:00:00Z',
          },
          {
            'id': 14,
            'title': 'Lake Geneva Cycle',
            'type': 'cycle',
            'user_id': 1,
            'is_public': false,
            'duration': 95.0,
            'distance_km': 35.0,
            'created_at': '2026-12-04T09:00:00Z',
            'started_at': '2026-12-04T09:00:00Z',
          },
        ]);

        await tester.pumpWidget(const MaterialApp(home: ActivityIndexScreen()));
        await tester.pumpAndSettle();

        // Filter by title containing "lake".
        await tester.enterText(
          find.byKey(const ValueKey<String>('activity_search_field')),
          'lake',
        );
        await tester.pumpAndSettle();

        // Sort by Longest distance (differs from default Newest order).
        await tester.tap(
          find.byKey(const ValueKey<String>('activity_sort_button')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(
            const ValueKey<String>('activity_sort_option_longestDistance'),
          ),
        );
        await tester.pumpAndSettle();

        // Exclude cycle via ActivityTypeFilterDropdown.
        await tester.tap(find.byType(ActivityTypeFilterDropdown));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey<String>('activity_filter_option_cycle')),
        );
        await tester.pumpAndSettle();
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();

        expect(find.byType(ActivityCard), findsNWidgets(2));
        expect(
          tester.getTopLeft(find.text('Morning Lake Jog')).dy,
          lessThan(tester.getTopLeft(find.text('Early Lake Sprint')).dy),
        );

        // Switch to Events and back to Activities.
        await tester.tap(find.text('Events'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Activities'));
        await tester.pumpAndSettle();

        expect(find.byType(ActivityCard), findsNWidgets(2));
        expect(find.text('Lake Geneva Cycle'), findsNothing);
        expect(find.text('Morges Bike Ride'), findsNothing);
        expect(find.text('Forest Trail Hike'), findsNothing);
        expect(
          find.byKey(const ValueKey<String>('activity_search_clear_button')),
          findsOneWidget,
        );
        expect(
          tester.getTopLeft(find.text('Morning Lake Jog')).dy,
          lessThan(tester.getTopLeft(find.text('Early Lake Sprint')).dy),
        );
      },
    );
  });
}
