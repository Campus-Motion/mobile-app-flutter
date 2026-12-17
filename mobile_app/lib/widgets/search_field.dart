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
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final String hintText;
  final FocusNode? focusNode;
  final TapRegionCallback? onTapOutside;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onClear;
  final Key? clearButtonKey;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      onTapOutside: onTapOutside,
      onSubmitted: onSubmitted,
      onChanged: onChanged,
      autocorrect: false,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: hintText,
        prefixIcon: const Icon(Icons.search),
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
        filled: true,
        fillColor: AppColors.surfaceLight,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
      ),
    );
  }
}
