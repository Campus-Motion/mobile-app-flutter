import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/models/activity.dart';
import 'package:mobile_app/widgets/app_card.dart';
import 'package:mobile_app/widgets/stat_item.dart';
import 'package:mobile_app/widgets/weekly_summary_card.dart';

Activity _activity({
  required int id,
  required DateTime createdAt,
  DateTime? startedAt,
  String type = 'run',
  double? duration,
  double? distanceKm,
}) {
  return Activity(
    id: id,
    title: 'Campus session $id',
    type: type,
    userId: 1,
    isPublic: false,
    createdAt: createdAt,
    startedAt: startedAt,
    duration: duration,
    distanceKm: distanceKm,
  );
}

void main() {
  group('WeeklySummaryCard.startOfCurrentWeek', () {
    test('normalizes mid-week, Monday, Sunday, and year boundaries', () {
      expect(
        WeeklySummaryCard.startOfCurrentWeek(DateTime(2026, 12, 9, 14, 30)),
        DateTime(2026, 12, 7),
      );
      expect(
        WeeklySummaryCard.startOfCurrentWeek(DateTime(2026, 12, 7, 0, 0)),
        DateTime(2026, 12, 7),
      );
      expect(
        WeeklySummaryCard.startOfCurrentWeek(DateTime(2026, 12, 13, 23, 59)),
        DateTime(2026, 12, 7),
      );
      expect(
        WeeklySummaryCard.startOfCurrentWeek(DateTime(2026, 1, 1, 10, 15)),
        DateTime(2025, 12, 29),
      );
    });
  });

  group('WeeklySummaryCard.compute', () {
    test('returns empty summary for an empty list', () {
      final result = WeeklySummaryCard.compute(
        const [],
        now: DateTime(2026, 12, 9, 14, 0),
      );

      expect(result.sessionCount, 0);
      expect(result.totalDistanceKm, 0.0);
      expect(result.totalDurationMinutes, 0.0);
    });

    test(
      'aggregates current-week activities from Monday 00:00 through now and excludes previous weeks and future entries',
      () {
        // Wednesday 2026-12-09 14:00 -> week starts Monday 2026-12-07 00:00
        final now = DateTime(2026, 12, 9, 14, 0);
        final activities = [
          // Exactly Monday 00:00 (included)
          _activity(
            id: 1,
            createdAt: DateTime(2026, 12, 7, 0, 0),
            distanceKm: 5.2,
            duration: 30.0,
          ),
          // Exactly now (included)
          _activity(
            id: 2,
            createdAt: now,
            type: 'cycle',
            distanceKm: 12.85,
            duration: 45.0,
          ),
          // Sunday 23:59:59 of previous week (excluded)
          _activity(
            id: 3,
            createdAt: DateTime(2026, 12, 6, 23, 59, 59),
            distanceKm: 20.0,
            duration: 120.0,
          ),
          // Older week (excluded)
          _activity(
            id: 4,
            createdAt: DateTime(2026, 11, 25, 8, 0),
            distanceKm: 8.0,
            duration: 50.0,
          ),
          // Future activity after now (excluded)
          _activity(
            id: 5,
            createdAt: DateTime(2026, 12, 9, 14, 1),
            distanceKm: 10.0,
            duration: 60.0,
          ),
        ];

        final result = WeeklySummaryCard.compute(activities, now: now);

        expect(result.sessionCount, 2);
        expect(result.totalDistanceKm, closeTo(18.05, 0.0001));
        expect(result.totalDurationMinutes, closeTo(75.0, 0.0001));
      },
    );

    test(
      'uses effectiveDate (startedAt) rather than createdAt for FIT imports',
      () {
        final now = DateTime(2026, 12, 9, 14, 0);
        final historicalFit = _activity(
          id: 1,
          createdAt: now,
          startedAt: DateTime(2026, 11, 1, 9, 0),
          distanceKm: 14.0,
          duration: 70.0,
        );
        final thisWeekFit = _activity(
          id: 2,
          createdAt: now,
          startedAt: DateTime(2026, 12, 8, 7, 30),
          distanceKm: 6.5,
          duration: 35.0,
        );

        final result = WeeklySummaryCard.compute([
          historicalFit,
          thisWeekFit,
        ], now: now);

        expect(result.sessionCount, 1);
        expect(result.totalDistanceKm, closeTo(6.5, 0.0001));
        expect(result.totalDurationMinutes, closeTo(35.0, 0.0001));
      },
    );

    test(
      'counts session even when distance or duration is null, zero, negative, or non-finite',
      () {
        final now = DateTime(2026, 12, 9, 14, 0);
        final activities = [
          _activity(
            id: 1,
            createdAt: DateTime(2026, 12, 8, 12, 0),
            distanceKm: null,
            duration: null,
          ),
          _activity(
            id: 2,
            createdAt: DateTime(2026, 12, 8, 18, 0),
            distanceKm: -3.0,
            duration: double.nan,
          ),
          _activity(
            id: 3,
            createdAt: DateTime(2026, 12, 9, 8, 0),
            distanceKm: 4.2,
            duration: 25.0,
          ),
        ];

        final result = WeeklySummaryCard.compute(activities, now: now);

        expect(result.sessionCount, 3);
        expect(result.totalDistanceKm, closeTo(4.2, 0.0001));
        expect(result.totalDurationMinutes, closeTo(25.0, 0.0001));
      },
    );
  });

  group('WeeklySummaryCard widget tests', () {
    testWidgets('shows one bar per day with the week minutes', (tester) async {
      final now = DateTime(2026, 12, 9, 14, 0); // Wednesday
      final activities = [
        _activity(
          id: 1,
          createdAt: DateTime(2026, 12, 7, 7, 30),
          distanceKm: 6.2,
          duration: 35.0,
        ),
        _activity(
          id: 2,
          createdAt: DateTime(2026, 12, 9, 9, 0),
          distanceKm: 10.3,
          duration: 60.0,
        ),
        // No recorded duration: a session, but no minutes on its day.
        _activity(
          id: 3,
          createdAt: DateTime(2026, 12, 8, 18, 0),
          distanceKm: 3.0,
          duration: null,
        ),
      ];

      expect(WeeklySummaryCard.minutesPerDay(activities, now: now), [
        35,
        0,
        60,
        0,
        0,
        0,
        0,
      ]);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WeeklySummaryCard(activities: activities, now: now),
          ),
        ),
      );
      for (final day in ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']) {
        expect(find.text(day), findsOneWidget);
      }
      expect(find.bySemanticsLabel('Wed: 60 min'), findsOneWidget);
      expect(find.bySemanticsLabel('Tue: 0 min'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'composes AppCard and three StatItem tiles with formatted totals and WCAG AA valueColor',
      (tester) async {
        final now = DateTime(2026, 12, 9, 14, 0);
        final activities = [
          _activity(
            id: 1,
            createdAt: DateTime(2026, 12, 7, 7, 30),
            distanceKm: 6.2,
            duration: 35.0,
          ),
          _activity(
            id: 2,
            createdAt: DateTime(2026, 12, 9, 9, 0),
            distanceKm: 10.3,
            duration: 60.0,
          ),
          // Previous week: excluded
          _activity(
            id: 3,
            createdAt: DateTime(2026, 12, 5, 10, 0),
            distanceKm: 30.0,
            duration: 150.0,
          ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: WeeklySummaryCard(activities: activities, now: now),
            ),
          ),
        );

        expect(find.byType(AppCard), findsOneWidget);
        expect(find.byType(StatItem), findsNWidgets(3));
        expect(find.text('This week'), findsOneWidget);

        expect(find.text('Sessions'), findsOneWidget);
        expect(find.text('2'), findsOneWidget);
        expect(find.text('Distance'), findsOneWidget);
        expect(find.text('16.5'), findsOneWidget);
        expect(find.text('km'), findsOneWidget);
        expect(find.text('Active time'), findsOneWidget);
        expect(find.text('1h 35'), findsOneWidget);
        expect(find.text('min'), findsOneWidget);

        final statItems = tester
            .widgetList<StatItem>(find.byType(StatItem))
            .toList();
        for (final item in statItems) {
          expect(item.valueColor, AppColors.primaryDark);
        }
      },
    );

    testWidgets(
      'renders zero values cleanly without overflow on a 320px screen when week is empty',
      (tester) async {
        tester.view.physicalSize = const Size(320, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final now = DateTime(2026, 12, 9, 14, 0);
        final previousWeekOnly = [
          _activity(
            id: 1,
            createdAt: DateTime(2026, 12, 1, 10, 0),
            distanceKm: 15.0,
            duration: 90.0,
          ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: WeeklySummaryCard(
                  activities: previousWeekOnly,
                  now: now,
                ),
              ),
            ),
          ),
        );

        expect(find.text('This week'), findsOneWidget);
        expect(find.text('Sessions'), findsOneWidget);
        expect(find.text('Distance'), findsOneWidget);
        expect(find.text('Active time'), findsOneWidget);
        expect(find.text('0'), findsNWidgets(2));
        expect(find.text('0.0'), findsOneWidget);
        expect(find.text('km'), findsOneWidget);
        expect(find.text('min'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'survives 320px width and 2.0x text scale with large totals without overflow',
      (tester) async {
        tester.view.physicalSize = const Size(320, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final now = DateTime(2026, 12, 9, 14, 0);
        final activities = [
          for (int i = 0; i < 14; i++)
            _activity(
              id: i + 1,
              createdAt: DateTime(2026, 12, 7, 8, 0).add(Duration(hours: i)),
              distanceKm: 12.5,
              duration: 65.0,
            ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(2.0)),
              child: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: WeeklySummaryCard(activities: activities, now: now),
                ),
              ),
            ),
          ),
        );

        expect(find.text('14'), findsOneWidget);
        expect(find.text('175.0'), findsOneWidget);
        expect(find.text('15h 10'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
