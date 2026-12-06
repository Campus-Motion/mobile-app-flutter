import 'package:flutter/material.dart';
import 'package:mobile_app/constants/colors.dart';

/// Outlined form field with a floating label, used by the profile and
/// "Propose your club" forms.
class LabeledTextField extends StatelessWidget {
  const LabeledTextField({
    super.key,
    required this.label,
    required this.controller,
    this.validator,
    this.keyboardType = TextInputType.text,
    this.enabled = true,
    this.suffixIcon,
    this.maxLength,
    this.maxLines = 1,
    this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final FormFieldValidator<String>? validator;
  final TextInputType keyboardType;
  final bool enabled;
  final IconData? suffixIcon;

  /// Shows a character counter when set.
  final int? maxLength;
  final int maxLines;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: color),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: TextFormField(
        controller: controller,
        keyboardType: keyboardType,
        enabled: enabled,
        maxLength: maxLength,
        maxLines: maxLines,
        onChanged: onChanged,
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(color: AppColors.textSecondary),
          alignLabelWithHint: maxLines > 1,
          suffixIcon: suffixIcon != null
              ? Icon(suffixIcon, color: AppColors.textMuted)
              : null,
          border: border(AppColors.divider),
          enabledBorder: border(AppColors.divider),
          focusedBorder: border(AppColors.primary),
          filled: true,
          fillColor: AppColors.cardBackground,
        ),
        validator: validator,
      ),
    );
  }
}
