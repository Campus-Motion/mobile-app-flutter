import 'package:flutter/material.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/widgets/app_card.dart';
import 'package:mobile_app/widgets/stat_item.dart';

/// Displays aggregated statistics and personal records for a sport discipline
/// split into two blocks with external headings: "Total" (activity count,
/// total distance, total time and optional total elevation gain/loss) and
/// "Best" (longest distance, longest duration and optional best elevation
/// defined as absolute elevation `D+ + |D-|`).
class DisciplineStatsCard extends StatelessWidget {
  final int activityCount;
  final double totalDistanceKm;
  final double totalDurationMinutes;
  final (int, int)? elevationGainLoss;
  final bool showElevation;
  final bool showCountOnly;
  final Color accentColor;
  final int? analyzedCount;
  final double? longestDistanceKm;
  final double? longestDurationMinutes;
  final int? biggestAbsoluteElevationM;

  const DisciplineStatsCard({
    super.key,
    required this.activityCount,
    required this.totalDistanceKm,
    required this.totalDurationMinutes,
    this.elevationGainLoss,
    this.showElevation = true,
    this.showCountOnly = false,
    this.accentColor = AppColors.primary,
    this.analyzedCount,
    this.longestDistanceKm,
    this.longestDurationMinutes,
    this.biggestAbsoluteElevationM,
  });

  static const String bestElevationInfoText =
      'Absolute elevation (ex: +10/-20 gives 30m)';

  static (String, String?) _formatDuration(double? minutes) {
    if (minutes == null) return ('--', null);
    final totalMins = minutes.round();
    final hrs = totalMins ~/ 60;
    final mins = totalMins % 60;
    final value = hrs > 0
        ? '${hrs}h ${mins.toString().padLeft(2, '0')}'
        : '$mins';
    return (value, 'min');
  }

  Widget _buildStatCell({
    required String label,
    required String value,
    String? unit,
    Widget? labelTrailing,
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
            valueColor: accentColor,
            labelTrailing: labelTrailing,
          ),
        ),
      ),
    );
  }

  Widget _buildSubsectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        ),
      ),
    );
  }

  Widget _buildElevationInfoButton() {
    return PopupMenuButton<void>(
      tooltip: 'Best elevation info',
      padding: EdgeInsets.zero,
      color: AppColors.cardBackground,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      itemBuilder: (context) => const [
        PopupMenuItem<void>(
          enabled: false,
          child: Text(
            bestElevationInfoText,
            style: TextStyle(fontSize: 13, color: AppColors.textPrimary),
          ),
        ),
      ],
      child: const Icon(
        Icons.info_outline,
        size: 14,
        color: AppColors.textSecondary,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (showCountOnly) {
      return AppCard(
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: StatItem(
              label: 'Activities',
              value: '$activityCount',
              valueColor: accentColor,
            ),
          ),
        ),
      );
    }

    final distanceValue = totalDistanceKm.toStringAsFixed(1);
    final (totalDurationValue, totalDurationUnit) = _formatDuration(
      totalDurationMinutes,
    );
    final elevationValue = elevationGainLoss != null
        ? '+${elevationGainLoss!.$1} / -${elevationGainLoss!.$2}'
        : '--';
    final hasMissingFit =
        analyzedCount != null && activityCount > analyzedCount!;
    final longestDistanceValue = longestDistanceKm != null
        ? longestDistanceKm!.toStringAsFixed(1)
        : '--';
    final (longestDurationValue, longestDurationUnit) = _formatDuration(
      longestDurationMinutes,
    );
    final bestElevationValue = biggestAbsoluteElevationM != null
        ? '${biggestAbsoluteElevationM!}'
        : '--';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildSubsectionTitle('Total'),
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showElevation) ...[
                Row(
                  children: [
                    _buildStatCell(
                      label: 'Activities',
                      value: '$activityCount',
                    ),
                    Container(height: 40, width: 1, color: AppColors.divider),
                    _buildStatCell(
                      label: 'Total distance',
                      value: distanceValue,
                      unit: 'km',
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Container(height: 1, color: AppColors.divider),
                ),
                Row(
                  children: [
                    _buildStatCell(
                      label: 'Total time',
                      value: totalDurationValue,
                      unit: totalDurationUnit,
                    ),
                    Container(height: 40, width: 1, color: AppColors.divider),
                    _buildStatCell(
                      label: 'Total elevation',
                      value: elevationValue,
                      unit: elevationGainLoss != null ? 'm' : null,
                    ),
                  ],
                ),
              ] else
                Row(
                  children: [
                    _buildStatCell(
                      label: 'Activities',
                      value: '$activityCount',
                    ),
                    Container(height: 40, width: 1, color: AppColors.divider),
                    _buildStatCell(
                      label: 'Total distance',
                      value: distanceValue,
                      unit: 'km',
                    ),
                    Container(height: 40, width: 1, color: AppColors.divider),
                    _buildStatCell(
                      label: 'Total time',
                      value: totalDurationValue,
                      unit: totalDurationUnit,
                    ),
                  ],
                ),
              if (hasMissingFit) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 16, bottom: 12),
                  child: Container(height: 1, color: AppColors.divider),
                ),
                Row(
                  children: [
                    const Icon(
                      Icons.info_outline,
                      size: 15,
                      color: AppColors.textSecondary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '$analyzedCount of $activityCount ${activityCount == 1 ? 'activity includes' : 'activities include'} GPS (.fit) data.',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        _buildSubsectionTitle('Best'),
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
          child: Row(
            children: [
              _buildStatCell(
                label: 'Longest distance',
                value: longestDistanceValue,
                unit: longestDistanceKm != null ? 'km' : null,
              ),
              Container(height: 40, width: 1, color: AppColors.divider),
              _buildStatCell(
                label: 'Longest duration',
                value: longestDurationValue,
                unit: longestDurationUnit,
              ),
              if (showElevation) ...[
                Container(height: 40, width: 1, color: AppColors.divider),
                _buildStatCell(
                  label: 'Best elevation',
                  value: bestElevationValue,
                  unit: biggestAbsoluteElevationM != null ? 'm' : null,
                  labelTrailing: _buildElevationInfoButton(),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
