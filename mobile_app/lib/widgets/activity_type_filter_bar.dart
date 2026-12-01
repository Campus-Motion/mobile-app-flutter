import 'package:flutter/material.dart';
import 'package:mobile_app/constants/activity_types.dart';
import 'package:mobile_app/constants/colors.dart';

/// Horizontal bar of activity-type filter chips supporting single-select or
/// multi-select filtering across Sport and Heatmap screens.
class ActivityTypeFilterBar extends StatelessWidget {
  static const Set<String> allTypeKeys = ActivityType.allKeySet;

  /// Maps any activity type string to one of [allTypeKeys], grouping unknown
  /// or empty values under `'other'`.
  static String normalizeType(String type) => ActivityType.normalizeKey(type);

  final Set<String> selectedTypes;
  final ValueChanged<String> onToggle;
  final bool showCheckmark;
  final EdgeInsetsGeometry padding;

  const ActivityTypeFilterBar({
    super.key,
    required this.selectedTypes,
    required this.onToggle,
    this.showCheckmark = true,
    this.padding = EdgeInsets.zero,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: padding,
      child: Row(
        children: [
          for (int i = 0; i < ActivityType.values.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            _buildChip(ActivityType.values[i]),
          ],
        ],
      ),
    );
  }

  Widget _buildChip(ActivityType type) {
    final isSelected = selectedTypes.contains(type.key);
    final color = type.color;

    return FilterChip(
      selected: isSelected,
      avatar: Icon(
        type.icon,
        size: 18,
        color: isSelected ? AppColors.cardBackground : color,
      ),
      label: Text(
        type.label,
        style: TextStyle(
          fontSize: 13,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
          color: isSelected ? AppColors.cardBackground : AppColors.textPrimary,
        ),
      ),
      backgroundColor: AppColors.surfaceLight,
      selectedColor: color,
      checkmarkColor: AppColors.cardBackground,
      showCheckmark: showCheckmark,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: isSelected ? color : AppColors.divider),
      ),
      onSelected: (_) => onToggle(type.key),
    );
  }
}
