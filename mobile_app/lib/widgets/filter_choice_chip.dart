import 'package:flutter/material.dart';
import 'package:mobile_app/constants/colors.dart';

/// One option of a single-choice list filter in the admin screens: solid
/// `primaryDark` when [selected], `surfaceLight` otherwise.
class FilterChoiceChip extends StatelessWidget {
  const FilterChoiceChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 13,
          fontWeight: selected ? FontWeight.bold : FontWeight.w500,
          color: selected ? AppColors.background : AppColors.textPrimary,
        ),
      ),
      selected: selected,
      showCheckmark: false,
      backgroundColor: AppColors.surfaceLight,
      selectedColor: AppColors.primaryDark,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(
          color: selected ? AppColors.primaryDark : AppColors.divider,
        ),
      ),
      onSelected: (_) => onSelected(),
    );
  }
}
