import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/activity.dart';
import 'package:mobile_app/widgets/personal_milestones_card.dart';

Activity _activity({
  required int id,
  required DateTime createdAt,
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
    duration: duration,
    distanceKm: distanceKm,
  );
}

void main() {
  group('PersonalMilestonesCard.compute', () {
    test('returns empty milestones for an empty list', () {
      final result = PersonalMilestonesCard.compute(
        const [],
        now: DateTime(2026, 12, 2, 10, 0),
      );

      expect(result.activeWeekStreak, 0);
      expect(result.activityCount, 0);
      expect(result.totalDurationMinutes, isNull);
    });

    test(
      'counts consecutive ISO weeks ending on current week and deduplicates same-week sessions',
      () {
        // Wednesday 2026-12-02 (ISO week starting Monday 2026-11-30)
        final now = DateTime(2026, 12, 2, 12, 0);
        final activities = [
          // Current week (two sessions in same ISO week)
          _activity(
            id: 1,
            createdAt: DateTime(2026, 11, 30, 8, 0),
            duration: 30,
          ),
          _activity(
            id: 2,
            createdAt: DateTime(2026, 12, 2, 18, 0),
            duration: 45,
          ),
          // Previous week (Sunday 2026-11-29 belongs to ISO week starting 2026-11-23)
          _activity(
            id: 3,
            createdAt: DateTime(2026, 11, 29, 17, 0),
            duration: 60,
          ),
          // Two weeks ago (ISO week starting 2026-11-16)
          _activity(
            id: 4,
            createdAt: DateTime(2026, 11, 18, 9, 0),
            duration: 25,
          ),
          // Gap on week of 2026-11-09, then activity on 2026-11-05 (should not count)
          _activity(
            id: 5,
            createdAt: DateTime(2026, 11, 5, 9, 0),
            duration: 50,
          ),
        ];

        final result = PersonalMilestonesCard.compute(activities, now: now);

        expect(result.activeWeekStreak, 3);
        expect(result.activityCount, 5);
        expect(result.totalDurationMinutes, 210.0);
      },
    );

    test(
      'keeps streak active when latest activity was in the previous ISO week',
      () {
        // Monday 2026-12-07 (no activity yet this week)
        final now = DateTime(2026, 12, 7, 9, 0);
        final activities = [
          _activity(
            id: 1,
            createdAt: DateTime(2026, 12, 4, 18, 0),
            duration: 40,
          ),
          _activity(
            id: 2,
            createdAt: DateTime(2026, 11, 25, 18, 0),
            duration: 30,
          ),
        ];

        final result = PersonalMilestonesCard.compute(activities, now: now);

        expect(result.activeWeekStreak, 2);
        expect(result.activityCount, 2);
        expect(result.totalDurationMinutes, 70.0);
      },
    );

    test('returns 0 streak when latest activity is two or more weeks old', () {
      final now = DateTime(2026, 12, 14, 9, 0);
      final activities = [
        _activity(
          id: 1,
          createdAt: DateTime(2026, 11, 28, 10, 0),
          duration: 35,
        ),
      ];

      final result = PersonalMilestonesCard.compute(activities, now: now);

      expect(result.activeWeekStreak, 0);
      expect(result.activityCount, 1);
      expect(result.totalDurationMinutes, 35.0);
    });

    test('handles ISO weeks across a year boundary (December to January)', () {
      // Wednesday 2026-01-07 (ISO week starting Monday 2026-01-05)
      final now = DateTime(2026, 1, 7, 12, 0);
      final activities = [
        // Week of 2026-01-05
        _activity(id: 1, createdAt: DateTime(2026, 1, 6, 8, 0)),
        // Week of 2025-12-29 (spans Dec 29..Jan 4)
        _activity(id: 2, createdAt: DateTime(2025, 12, 31, 16, 0)),
        // Week of 2025-12-22
        _activity(id: 3, createdAt: DateTime(2025, 12, 24, 11, 0)),
      ];

      final result = PersonalMilestonesCard.compute(activities, now: now);

      expect(result.activeWeekStreak, 3);
      expect(result.totalDurationMinutes, isNull);
    });
  });

  group('PersonalMilestonesCard widget tests', () {
    testWidgets('is hidden when activities list is empty', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: PersonalMilestonesCard(activities: [])),
        ),
      );

      expect(find.text('Personal milestones'), findsNothing);
      expect(find.text('Week streak'), findsNothing);
    });

    testWidgets(
      'renders streak, activity count and total time and survives 320px width',
      (tester) async {
        tester.view.physicalSize = const Size(320, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final now = DateTime(2026, 12, 2, 12, 0);
        final activities = [
          _activity(
            id: 1,
            createdAt: DateTime(2026, 12, 1, 8, 0),
            duration: 75,
          ),
          _activity(
            id: 2,
            createdAt: DateTime(2026, 11, 26, 8, 0),
            duration: 50,
          ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: PersonalMilestonesCard(activities: activities, now: now),
              ),
            ),
          ),
        );

        expect(find.text('Personal milestones'), findsOneWidget);
        expect(find.text('Week streak'), findsOneWidget);
        expect(find.text('2'), findsNWidgets(2));
        expect(find.text('wks'), findsOneWidget);
        expect(find.text('Activities'), findsOneWidget);
        expect(find.text('Total time'), findsOneWidget);
        expect(find.text('2h 5m'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('uses singular wk unit for a 1-week streak', (tester) async {
      final now = DateTime(2026, 12, 2, 12, 0);
      final activities = [
        _activity(id: 1, createdAt: DateTime(2026, 12, 1, 8, 0)),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PersonalMilestonesCard(activities: activities, now: now),
          ),
        ),
      );

      expect(find.text('wk'), findsOneWidget);
      expect(find.text('--'), findsOneWidget);
    });
  });
}
