import 'package:flutter/material.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/constants/typography.dart';
import 'package:mobile_app/models/activity.dart';
import 'package:mobile_app/widgets/app_card.dart';
import 'package:mobile_app/widgets/discipline_stats_card.dart';
import 'package:mobile_app/widgets/stat_item.dart';

/// Current-week activity totals computed locally from a user's activities.
class WeeklyActivitySummary {
  final int sessionCount;
  final double totalDistanceKm;
  final double totalDurationMinutes;

  const WeeklyActivitySummary({
    required this.sessionCount,
    required this.totalDistanceKm,
    required this.totalDurationMinutes,
  });

  static const WeeklyActivitySummary empty = WeeklyActivitySummary(
    sessionCount: 0,
    totalDistanceKm: 0.0,
    totalDurationMinutes: 0.0,
  );
}

/// Reusable summary card showing the user's current-week activity totals
/// (Monday 00:00 local time through now) built with [AppCard] and [StatItem].
class WeeklySummaryCard extends StatelessWidget {
  final List<Activity> activities;
  final DateTime? now;

  const WeeklySummaryCard({super.key, required this.activities, this.now});

  /// Returns Monday 00:00:00 local time for the week containing [now].
  static DateTime startOfCurrentWeek(DateTime now) {
    final local = now.toLocal();
    return DateTime(
      local.year,
      local.month,
      local.day - (local.weekday - DateTime.monday),
    );
  }

  /// Pure local computation of current-week totals (Monday 00:00 through
  /// [now]) from [activities].
  static WeeklyActivitySummary compute(
    List<Activity> activities, {
    DateTime? now,
  }) {
    if (activities.isEmpty) {
      return WeeklyActivitySummary.empty;
    }

    final reference = (now ?? DateTime.now()).toLocal();
    final weekStart = startOfCurrentWeek(reference);

    int sessionCount = 0;
    double totalDistanceKm = 0.0;
    double totalDurationMinutes = 0.0;

    for (final activity in activities) {
      final activityTime = activity.effectiveDate.toLocal();
      if (activityTime.isBefore(weekStart) || activityTime.isAfter(reference)) {
        continue;
      }

      sessionCount++;
      final distanceKm = activity.distanceKm;
      if (distanceKm != null && distanceKm.isFinite && distanceKm > 0) {
        totalDistanceKm += distanceKm;
      }
      final duration = activity.duration;
      if (duration != null && duration.isFinite && duration > 0) {
        totalDurationMinutes += duration;
      }
    }

    return WeeklyActivitySummary(
      sessionCount: sessionCount,
      totalDistanceKm: totalDistanceKm,
      totalDurationMinutes: totalDurationMinutes,
    );
  }

  /// Recorded active minutes per day of the current week, Monday first.
  /// Activities without a valid duration add nothing, as in [compute].
  static List<double> minutesPerDay(
    List<Activity> activities, {
    DateTime? now,
  }) {
    final reference = (now ?? DateTime.now()).toLocal();
    final weekStart = startOfCurrentWeek(reference);
    final days = List<double>.filled(7, 0);
    for (final activity in activities) {
      final time = activity.effectiveDate.toLocal();
      if (time.isBefore(weekStart) || time.isAfter(reference)) continue;
      final duration = activity.duration;
      if (duration == null || !duration.isFinite || duration <= 0) continue;
      days[time.weekday - DateTime.monday] += duration;
    }
    return days;
  }

  Widget _buildDayBars(List<double> minutes, int today) {
    const labels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const maxHeight = 44.0;
    final peak = minutes.reduce((a, b) => a > b ? a : b);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Semantics(
              label: '${labels[i]}: ${minutes[i].round()} min',
              excludeSemantics: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    height: peak == 0
                        ? 4
                        : 4 + (maxHeight - 4) * minutes[i] / peak,
                    margin: const EdgeInsets.symmetric(horizontal: 5),
                    decoration: BoxDecoration(
                      color: minutes[i] == 0
                          ? AppColors.primaryLight
                          : i == today
                          ? AppColors.primaryDark
                          : AppColors.primary,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      labels[i],
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: i == today
                            ? FontWeight.w800
                            : FontWeight.w500,
                        color: i == today
                            ? AppColors.primaryDark
                            : AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildStatCell({
    required String label,
    required String value,
    String? unit,
  }) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: StatItem(
            label: label,
            value: value,
            unit: unit,
            valueColor: AppColors.primaryDark,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final reference = (now ?? DateTime.now()).toLocal();
    final summary = compute(activities, now: reference);
    final (durationValue, durationUnit) = DisciplineStatsCard.formatDuration(
      summary.totalDurationMinutes,
    );

    return AppCard(
      padding: const EdgeInsets.all(16),
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('This week', style: AppType.display(20)),
          const SizedBox(height: 12),
          Row(
            children: [
              _buildStatCell(
                label: 'Sessions',
                value: '${summary.sessionCount}',
              ),
              Container(height: 36, width: 1, color: AppColors.divider),
              _buildStatCell(
                label: 'Distance',
                value: summary.totalDistanceKm.toStringAsFixed(1),
                unit: 'km',
              ),
              Container(height: 36, width: 1, color: AppColors.divider),
              _buildStatCell(
                label: 'Active time',
                value: durationValue,
                unit: durationUnit,
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildDayBars(
            minutesPerDay(activities, now: reference),
            reference.weekday - DateTime.monday,
          ),
        ],
      ),
    );
  }
}
