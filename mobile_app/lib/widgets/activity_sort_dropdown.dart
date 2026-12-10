import 'package:flutter/material.dart';
import 'package:mobile_app/constants/colors.dart';

/// Sort orders available for the personal activity list.
enum ActivitySortOption {
  newest('Newest'),
  longestDistance('Longest distance'),
  longestDuration('Longest duration');

  final String label;
  const ActivitySortOption(this.label);
}

/// Discreet dropdown button that opens a menu of [ActivitySortOption] values
/// for ordering the Activity Hub list, with a minimum 48x48 tap target.
class ActivitySortDropdown extends StatelessWidget {
  final ActivitySortOption selectedOption;
  final ValueChanged<ActivitySortOption> onSelected;

  const ActivitySortDropdown({
    super.key,
    required this.selectedOption,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final isNonDefault = selectedOption != ActivitySortOption.newest;
    final labelColor = isNonDefault
        ? AppColors.textPrimary
        : AppColors.textSecondary;

    return PopupMenuButton<ActivitySortOption>(
      key: const ValueKey<String>('activity_sort_button'),
      tooltip: 'Sort activities',
      initialValue: selectedOption,
      color: AppColors.cardBackground,
      surfaceTintColor: AppColors.cardBackground,
      elevation: 4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.divider),
      ),
      onSelected: onSelected,
      itemBuilder: (context) => ActivitySortOption.values.map((option) {
        final isSelected = option == selectedOption;
        return PopupMenuItem<ActivitySortOption>(
          key: ValueKey<String>('activity_sort_option_${option.name}'),
          value: option,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 18,
                height: 18,
                child: isSelected
                    ? const Icon(
                        Icons.check,
                        size: 16,
                        color: AppColors.textPrimary,
                      )
                    : null,
              ),
              const SizedBox(width: 8),
              Text(
                option.label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
        );
      }).toList(),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: kMinInteractiveDimension,
          minHeight: kMinInteractiveDimension,
        ),
        child: Center(
          widthFactor: 1.0,
          heightFactor: 1.0,
          child: Material(
            color: AppColors.cardBackground,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.sort, size: 14, color: labelColor),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      selectedOption.label,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: labelColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(Icons.expand_more, size: 16, color: labelColor),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
