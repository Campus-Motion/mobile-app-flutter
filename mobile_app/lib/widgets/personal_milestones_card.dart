import 'package:flutter/material.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/models/activity.dart';
import 'package:mobile_app/widgets/app_card.dart';

/// Cross-sport personal highlights computed locally from a user's activities.
class PersonalMilestones {
  final int activeWeekStreak;
  final int activityCount;

  const PersonalMilestones({
    required this.activeWeekStreak,
    required this.activityCount,
  });

  static const PersonalMilestones empty = PersonalMilestones(
    activeWeekStreak: 0,
    activityCount: 0,
  );
}

/// Reusable profile summary card displaying cross-sport highlights:
/// number of activities and consecutive active ISO weeks.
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
    for (final activity in activities) {
      activeWeeks.add(isoWeekStart(activity.effectiveDate));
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
    );
  }

  Widget _buildMilestoneLine(String label, int value) {
    return Text.rich(
      TextSpan(
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w500,
          color: AppColors.textSecondary,
        ),
        children: [
          TextSpan(text: '$label: '),
          TextSpan(
            text: '$value',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (activities.isEmpty) {
      return const SizedBox.shrink();
    }

    final milestones = compute(activities, now: now);

    return AppCard(
      padding: const EdgeInsets.all(16),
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
          const SizedBox(height: 12),
          _buildMilestoneLine('Number of activities', milestones.activityCount),
          const SizedBox(height: 8),
          _buildMilestoneLine('Week Streak', milestones.activeWeekStreak),
        ],
      ),
    );
  }
}
