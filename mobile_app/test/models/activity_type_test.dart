import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/constants/activity_types.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/models/activity.dart';
import 'package:mobile_app/widgets/activity_card.dart';

void main() {
  group('ActivityType single source of truth', () {
    test(
      'defines the six harmonized sports in canonical order without climbing',
      () {
        expect(ActivityType.values, const [
          ActivityType.run,
          ActivityType.cycle,
          ActivityType.walk,
          ActivityType.hike,
          ActivityType.swim,
          ActivityType.other,
        ]);

        expect(
          ActivityType.allKeys,
          ActivityType.values.map((t) => t.key).toList(),
        );
        expect(ActivityType.allKeys, const [
          'run',
          'cycle',
          'walk',
          'hike',
          'swim',
          'other',
        ]);
        expect(ActivityType.allKeySet, ActivityType.allKeys.toSet());
        expect(ActivityType.allKeys, isNot(contains('climbing')));
      },
    );

    test(
      'provides unified short labels, icons, AppColors tokens and speeds',
      () {
        expect(ActivityType.values.map((t) => t.label).toList(), const [
          'Run',
          'Cycle',
          'Walk',
          'Hike',
          'Swim',
          'Other',
        ]);

        expect(ActivityType.run.color, AppColors.activityRun);
        expect(ActivityType.cycle.color, AppColors.activityCycle);
        expect(ActivityType.walk.color, AppColors.activityWalk);
        expect(ActivityType.hike.color, AppColors.activityHike);
        expect(ActivityType.swim.color, AppColors.activitySwim);
        expect(ActivityType.other.color, AppColors.activityDefault);

        expect(ActivityType.run.icon, Icons.directions_run);
        expect(ActivityType.cycle.icon, Icons.pedal_bike);
        expect(ActivityType.walk.icon, Icons.directions_walk);
        expect(ActivityType.hike.icon, Icons.terrain);
        expect(ActivityType.swim.icon, Icons.pool);
        expect(ActivityType.other.icon, Icons.fitness_center);

        for (final type in ActivityType.values) {
          expect(ActivityCard.getActivityIcon(type.key), type.icon);
          expect(ActivityCard.getActivityColor(type.key), type.color);
          expect(Activity.defaultSpeedKmh(type.key), type.defaultSpeedKmh);
        }
      },
    );

    test('fromKey and normalizeKey fall back to other for unknown values', () {
      expect(ActivityType.fromKey('RUN'), ActivityType.run);
      expect(ActivityType.fromKey(' cycle '), ActivityType.cycle);
      expect(ActivityType.fromKey('climbing'), ActivityType.other);
      expect(ActivityType.fromKey(''), ActivityType.other);
      expect(ActivityType.fromKey(null), ActivityType.other);

      expect(ActivityType.normalizeKey('WALK'), 'walk');
      expect(ActivityType.normalizeKey('climbing'), 'other');
      expect(ActivityCard.getActivityIcon('climbing'), ActivityType.other.icon);
      expect(
        ActivityCard.getActivityColor('climbing'),
        ActivityType.other.color,
      );
    });

    test('defaultTitle formats morning, afternoon and evening titles', () {
      expect(
        ActivityType.run.defaultTitle(now: DateTime(2026, 12, 1, 8, 0)),
        'Morning Run',
      );
      expect(
        ActivityType.cycle.defaultTitle(now: DateTime(2026, 12, 1, 14, 0)),
        'Afternoon Cycle',
      );
      expect(
        ActivityType.other.defaultTitle(now: DateTime(2026, 12, 1, 20, 0)),
        'Evening Workout',
      );
    });

    test(
      'buildActivityTypeDropdownItems mirrors ActivityType.values order',
      () {
        final items = buildActivityTypeDropdownItems();
        expect(items.map((item) => item.value).toList(), ActivityType.allKeys);
      },
    );
  });
}
