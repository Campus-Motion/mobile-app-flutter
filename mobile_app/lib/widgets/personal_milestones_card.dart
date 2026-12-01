import 'package:flutter/material.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/models/activity.dart';
import 'package:mobile_app/widgets/activity_card.dart';
import 'package:mobile_app/widgets/app_card.dart';
import 'package:mobile_app/widgets/stat_item.dart';

/// Cross-sport personal highlights computed locally from a user's activities.
class PersonalMilestones {
  final int activeWeekStreak;
  final int activityCount;
  final double? totalDurationMinutes;

  const PersonalMilestones({
    required this.activeWeekStreak,
    required this.activityCount,
    required this.totalDurationMinutes,
  });

  static const PersonalMilestones empty = PersonalMilestones(
    activeWeekStreak: 0,
    activityCount: 0,
    totalDurationMinutes: null,
  );
}

/// Reusable profile summary card displaying cross-sport highlights:
/// consecutive active ISO weeks, total activities and total duration.
///
/// Hidden automatically when [activities] is empty.
class PersonalMilestonesCard extends StatelessWidget {
  final List<Activity> activities;
  final DateTime? now;

  const PersonalMilestonesCard({super.key, required this.activities, this.now});

  /// Normalizes [dateTime] to Monday 00:00 UTC of its local ISO 8601 week so
  /// subtracting 7-day steps never suffers from DST or year-boundary drift.
  static DateTime isoWeekStart(DateTime dateTime) {
    final local = dateTime.toLocal();
    final dateOnly = DateTime.utc(local.year, local.month, local.day);
    return dateOnly.subtract(Duration(days: local.weekday - DateTime.monday));
  }

  /// Pure local computation of cross-sport milestones from [activities].
  static PersonalMilestones compute(
    List<Activity> activities, {
    DateTime? now,
  }) {
    if (activities.isEmpty) {
      return PersonalMilestones.empty;
    }

    final activeWeeks = <DateTime>{};
    double durationSum = 0.0;
    bool hasDuration = false;

    for (final activity in activities) {
      activeWeeks.add(isoWeekStart(activity.createdAt));
      final dur = activity.duration;
      if (dur != null && dur > 0) {
        durationSum += dur;
        hasDuration = true;
      }
    }

    final currentWeek = isoWeekStart(now ?? DateTime.now());
    final previousWeek = currentWeek.subtract(const Duration(days: 7));

    DateTime? cursor;
    if (activeWeeks.contains(currentWeek)) {
      cursor = currentWeek;
    } else if (activeWeeks.contains(previousWeek)) {
      cursor = previousWeek;
    }

    int streak = 0;
    while (cursor != null && activeWeeks.contains(cursor)) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 7));
    }

    return PersonalMilestones(
      activeWeekStreak: streak,
      activityCount: activities.length,
      totalDurationMinutes: hasDuration ? durationSum : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (activities.isEmpty) {
      return const SizedBox.shrink();
    }

    final milestones = compute(activities, now: now);
    final streakUnit = milestones.activeWeekStreak == 1 ? 'wk' : 'wks';
    final durationText = ActivityCard.getActivityDurationString(
      milestones.totalDurationMinutes,
    );

    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Personal milestones',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: StatItem(
                    label: 'Week streak',
                    value: '${milestones.activeWeekStreak}',
                    unit: streakUnit,
                  ),
                ),
              ),
              Container(height: 40, width: 1, color: AppColors.divider),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: StatItem(
                    label: 'Activities',
                    value: '${milestones.activityCount}',
                  ),
                ),
              ),
              Container(height: 40, width: 1, color: AppColors.divider),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: StatItem(label: 'Total time', value: durationText),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
