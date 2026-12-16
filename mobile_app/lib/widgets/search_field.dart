import 'package:flutter/material.dart';
import 'package:mobile_app/constants/colors.dart';

/// Filled search input with a search icon (Find people, Clubs, Activity Hub).
class SearchField extends StatelessWidget {
  const SearchField({
    super.key,
    required this.controller,
    required this.onChanged,
    required this.hintText,
    this.focusNode,
    this.onTapOutside,
    this.onSubmitted,
    this.onClear,
    this.clearButtonKey,
    this.dense = false,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final String hintText;
  final FocusNode? focusNode;
  final TapRegionCallback? onTapOutside;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onClear;
  final Key? clearButtonKey;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: dense
          ? const BorderSide(color: AppColors.divider)
          : BorderSide.none,
    );

    return TextField(
      controller: controller,
      focusNode: focusNode,
      onTapOutside: onTapOutside,
      onSubmitted: onSubmitted,
      onChanged: onChanged,
      autocorrect: false,
      textInputAction: TextInputAction.search,
      style: dense
          ? const TextStyle(fontSize: 14, color: AppColors.textPrimary)
          : null,
      decoration: InputDecoration(
        hintText: hintText,
        hintStyle: dense
            ? const TextStyle(fontSize: 13, color: AppColors.textMuted)
            : null,
        prefixIcon: dense
            ? const Icon(Icons.search, size: 18, color: AppColors.textMuted)
            : const Icon(Icons.search),
        prefixIconConstraints: dense
            ? const BoxConstraints(minWidth: 40, minHeight: 48)
            : null,
        suffixIcon: onClear != null
            ? IconButton(
                key: clearButtonKey,
                tooltip: 'Clear search',
                icon: const Icon(
                  Icons.close,
                  size: 18,
                  color: AppColors.textMuted,
                ),
                onPressed: onClear,
              )
            : null,
        suffixIconConstraints: onClear != null
            ? const BoxConstraints(minWidth: 48, minHeight: 48)
            : null,
        isDense: dense,
        filled: true,
        fillColor: AppColors.surfaceLight,
        border: border,
        enabledBorder: dense ? border : null,
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: dense ? AppColors.primaryDark : AppColors.primary,
            width: 1.5,
          ),
        ),
        contentPadding: dense
            ? const EdgeInsets.symmetric(horizontal: 12, vertical: 12)
            : const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
    );
  }
}
