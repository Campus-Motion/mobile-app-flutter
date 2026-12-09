import 'package:flutter/material.dart';
import 'package:mobile_app/constants/colors.dart';

/// Large bold section title used to separate content blocks on a screen
/// (e.g. "Upcoming Events", "Latest News" on the Home dashboard).
class SectionHeader extends StatelessWidget {
  final String title;
  final EdgeInsetsGeometry padding;
  final Widget? trailing;

  const SectionHeader({
    super.key,
    required this.title,
    this.padding = EdgeInsets.zero,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final titleWidget = Text(
      title,
      style: const TextStyle(
        fontSize: 28,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
        color: AppColors.textPrimary,
      ),
    );

    return Padding(
      padding: padding,
      child: trailing == null
          ? Align(alignment: Alignment.centerLeft, child: titleWidget)
          : Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: titleWidget),
                const SizedBox(width: 8),
                trailing!,
              ],
            ),
    );
  }
}
