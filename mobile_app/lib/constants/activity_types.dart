import 'package:flutter/material.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/models/activity_type.dart';

export 'package:mobile_app/models/activity_type.dart';

/// UI icon and colour mapping for every [ActivityType].
///
/// Uses exhaustive switches so adding a new [ActivityType] forces updating
/// its icon and colour token at compile time.
extension ActivityTypeStyle on ActivityType {
  IconData get icon => switch (this) {
    ActivityType.run => Icons.directions_run,
    ActivityType.cycle => Icons.pedal_bike,
    ActivityType.walk => Icons.directions_walk,
    ActivityType.hike => Icons.terrain,
    ActivityType.swim => Icons.pool,
    ActivityType.other => Icons.fitness_center,
  };

  Color get color => switch (this) {
    ActivityType.run => AppColors.activityRun,
    ActivityType.cycle => AppColors.activityCycle,
    ActivityType.walk => AppColors.activityWalk,
    ActivityType.hike => AppColors.activityHike,
    ActivityType.swim => AppColors.activitySwim,
    ActivityType.other => AppColors.activityDefault,
  };
}

/// Builds harmonized dropdown menu items in canonical [ActivityType.values]
/// order, pairing each sport's icon, colour token and short label.
List<DropdownMenuItem<String>> buildActivityTypeDropdownItems() {
  return [
    for (final type in ActivityType.values)
      DropdownMenuItem<String>(
        value: type.key,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(type.icon, size: 18, color: type.color),
            const SizedBox(width: 8),
            Text(type.label),
          ],
        ),
      ),
  ];
}
