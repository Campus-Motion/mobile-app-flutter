import 'package:flutter/material.dart';
import 'package:mobile_app/constants/typography.dart';

/// Large bold section title used to separate content blocks on a screen
/// (e.g. "More events", "Latest news" on the Home dashboard).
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
    final titleWidget = Text(title, style: AppType.display(24));

    return Padding(
      padding: padding,
      child: trailing == null
          ? Align(alignment: Alignment.centerLeft, child: titleWidget)
          // The trailing action moves under the title when both do not fit,
          // so the title never breaks mid-word at large text sizes.
          // Full width, so the action sits at the right edge in any parent.
          : SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                children: [titleWidget, trailing!],
              ),
            ),
    );
  }
}
