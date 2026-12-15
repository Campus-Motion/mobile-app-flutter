import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_app/screens/app/activity/index.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';
import 'package:mobile_app/widgets/activity_card.dart';
import 'package:mobile_app/widgets/error_state.dart';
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

  group('ActivityIndexScreen weekly summary integration', () {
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
      'displays WeeklySummaryCard above activity list using only current-week activities without extra API requests',
      (tester) async {
        configureViewport(tester);

        int activitiesGetCount = 0;
        MockDataService().requestOverride = (method, path) {
          if (method == 'GET' && path.startsWith('/users/me/activities')) {
            activitiesGetCount++;
          }
          return null;
        };

        final now = DateTime.now();
        final weekStart = WeeklySummaryCard.startOfCurrentWeek(now);
        final thisWeekFirst = weekStart;
        final thisWeekSecond =
            now.isAfter(weekStart.add(const Duration(minutes: 1)))
            ? now.subtract(const Duration(minutes: 1))
            : weekStart;
        final lastWeekTime = weekStart.subtract(const Duration(hours: 2));

        MockDataService().seedMockActivities([
          {
            'id': 1,
            'title': 'Monday Morning Loop',
            'type': 'run',
            'user_id': 1,
            'is_public': false,
            'duration': 32.0,
            'distance_km': 6.4,
            'created_at': thisWeekFirst.toUtc().toIso8601String(),
            'started_at': thisWeekFirst.toUtc().toIso8601String(),
          },
          {
            'id': 2,
            'title': 'Recent Campus Ride',
            'type': 'cycle',
            'user_id': 1,
            'is_public': false,
            'duration': 43.0,
            'distance_km': 15.2,
            'created_at': thisWeekSecond.toUtc().toIso8601String(),
            'started_at': thisWeekSecond.toUtc().toIso8601String(),
          },
          {
            'id': 3,
            'title': 'Last Week Long Run',
            'type': 'run',
            'user_id': 1,
            'is_public': false,
            'duration': 90.0,
            'distance_km': 18.0,
            'created_at': lastWeekTime.toUtc().toIso8601String(),
            'started_at': lastWeekTime.toUtc().toIso8601String(),
          },
        ]);

        await tester.pumpWidget(const MaterialApp(home: ActivityIndexScreen()));
        await tester.pumpAndSettle();

        expect(activitiesGetCount, 1);
        expect(find.byType(WeeklySummaryCard), findsOneWidget);
        expect(find.text('This week'), findsOneWidget);
        expect(find.text('2'), findsOneWidget);
        expect(find.text('21.6'), findsOneWidget);
        expect(find.text('1h 15'), findsOneWidget);

        // WeeklySummaryCard appears above the activity list cards
        final summaryBottom = tester
            .getBottomLeft(find.byType(WeeklySummaryCard))
            .dy;
        final firstActivityTop = tester
            .getTopLeft(find.byType(ActivityCard).first)
            .dy;
        expect(summaryBottom, lessThan(firstActivityTop));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'displays zero values cleanly without overflow on a 320px screen when there are no activities',
      (tester) async {
        configureViewport(tester, size: const Size(320, 640), pixelRatio: 1.0);
        MockDataService().seedMockActivities(const []);

        await tester.pumpWidget(const MaterialApp(home: ActivityIndexScreen()));
        await tester.pumpAndSettle();

        expect(find.byType(WeeklySummaryCard), findsOneWidget);
        expect(find.text('This week'), findsOneWidget);
        expect(find.text('0'), findsNWidgets(2));
        expect(find.text('0.0'), findsOneWidget);
        expect(find.text('No activities tracked yet.'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('hides WeeklySummaryCard when initial activity load fails', (
      tester,
    ) async {
      configureViewport(tester);
      MockDataService().requestOverride = (method, path) {
        if (method == 'GET' && path.startsWith('/users/me/activities')) {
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
      expect(find.byType(WeeklySummaryCard), findsNothing);
    });
  });
}
