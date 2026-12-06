import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_app/screens/app/activity/index.dart';
import 'package:mobile_app/screens/app/profile/index.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';
import 'package:mobile_app/widgets/app_button.dart';
import 'package:mobile_app/widgets/error_state.dart';

void main() {
  void configureViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  List<Map<String, dynamic>> buildPagedMockActivities() {
    final baseTime = DateTime.utc(2026, 11, 1, 8, 0);
    return [
      for (int i = 1; i <= 25; i++)
        {
          'id': i,
          'title': 'Paginated Run #$i',
          'type': 'run',
          'user_id': 1,
          'is_public': false,
          'duration': 30.0,
          'distance_km': 5.0,
          'created_at': baseTime.add(Duration(hours: i)).toIso8601String(),
          'started_at': baseTime.add(Duration(hours: i)).toIso8601String(),
        },
      {
        'id': 900,
        'title': 'Other Member Public Activity',
        'type': 'run',
        'user_id': 2,
        'is_public': true,
        'duration': 45.0,
        'distance_km': 9.0,
        'created_at': baseTime.add(const Duration(days: 10)).toIso8601String(),
        'started_at': baseTime.add(const Duration(days: 10)).toIso8601String(),
      },
    ];
  }

  group('Personal activity cursor pagination', () {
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

    testWidgets(
      'ActivityIndexScreen loads page 1, appends page 2 via Load more, hides footer when done, and excludes other users',
      (tester) async {
        configureViewport(tester);
        MockDataService().seedMockActivities(buildPagedMockActivities());

        await tester.pumpWidget(const MaterialApp(home: ActivityIndexScreen()));
        await tester.pumpAndSettle();

        expect(find.text('Paginated Run #25'), findsOneWidget);
        expect(find.text('Other Member Public Activity'), findsNothing);

        final listScrollable = find.descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        );
        final loadMoreFinder = find.byKey(
          const ValueKey<String>('load_more_activities_button'),
        );
        await tester.scrollUntilVisible(
          loadMoreFinder,
          400,
          scrollable: listScrollable,
        );
        await tester.pumpAndSettle();
        expect(loadMoreFinder, findsOneWidget);
        expect(find.text('Paginated Run #1'), findsNothing);

        await tester.tap(loadMoreFinder);
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('Paginated Run #1'),
          400,
          scrollable: listScrollable,
        );
        await tester.pumpAndSettle();

        expect(find.text('Paginated Run #1'), findsOneWidget);
        expect(loadMoreFinder, findsNothing);
        expect(find.text('Other Member Public Activity'), findsNothing);
      },
    );

    testWidgets(
      'ActivityIndexScreen renders ErrorState on initial failure and recovers on Retry',
      (tester) async {
        configureViewport(tester);
        bool shouldFail = true;
        MockDataService().requestOverride = (method, path) {
          if (shouldFail &&
              method == 'GET' &&
              path.startsWith('/users/me/activities')) {
            return http.Response(
              json.encode({'message': 'Database unavailable'}),
              500,
              headers: {'content-type': 'application/json'},
            );
          }
          return null;
        };

        await tester.pumpWidget(const MaterialApp(home: ActivityIndexScreen()));
        await tester.pumpAndSettle();

        expect(find.byType(ErrorState), findsOneWidget);
        expect(
          find.text('Your activities could not be loaded. Please try again.'),
          findsAtLeastNWidgets(1),
        );

        shouldFail = false;
        await tester.tap(find.widgetWithText(AppButton, 'Retry'));
        await tester.pumpAndSettle();

        expect(find.byType(ErrorState), findsNothing);
        expect(find.text('Evening Innovation Park Run'), findsOneWidget);
      },
    );

    testWidgets(
      'ProfileIndexScreen loads only owned activities and displays started_at date',
      (tester) async {
        configureViewport(tester);
        MockDataService().seedMockActivities([
          {
            'id': 1,
            'title': 'Robin Historical FIT Run',
            'type': 'run',
            'user_id': 1,
            'is_public': false,
            'duration': 35.0,
            'distance_km': 6.0,
            'created_at': '2026-12-06T10:00:00Z',
            'started_at': '2026-09-14T08:00:00Z',
          },
          {
            'id': 2,
            'title': 'Other Member Public Activity',
            'type': 'run',
            'user_id': 2,
            'is_public': true,
            'duration': 45.0,
            'distance_km': 9.0,
            'created_at': '2026-12-06T11:00:00Z',
            'started_at': '2026-12-06T11:00:00Z',
          },
        ]);

        await tester.pumpWidget(const MaterialApp(home: ProfileIndexScreen()));
        await tester.pumpAndSettle();

        expect(find.text('Robin Historical FIT Run'), findsOneWidget);
        expect(find.text('Sep 14, 2026'), findsOneWidget);
        expect(find.text('Other Member Public Activity'), findsNothing);
      },
    );
  });
}
