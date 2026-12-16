import 'package:flutter/material.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/widgets/campus_icon.dart';

class CampusMotionBottomBar extends StatelessWidget {
  final int currentIndex;

  const CampusMotionBottomBar({super.key, required this.currentIndex});

  void _handleTap(BuildContext context, int index) {
    if (index == currentIndex) return;
    Navigator.pushReplacementNamed(
      context,
      AppRoutes.tabRoute(index),
      arguments: currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.cardBackground,
        border: Border(top: BorderSide(color: AppColors.divider)),
      ),
      child: SafeArea(
        // Ensures it doesn't overlap with iPhone "home bar"
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildNavItem(context, 0, CampusIconType.home, "Home"),
              _buildNavItem(context, 1, CampusIconType.sport, "Sport"),
              _buildNavItem(context, 2, CampusIconType.social, "Social"),
              _buildNavItem(context, 3, CampusIconType.profile, "Profile"),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem(
    BuildContext context,
    int index,
    CampusIconType icon,
    String label,
  ) {
    final bool isActive = currentIndex == index;
    final Color color = isActive ? AppColors.primaryDark : AppColors.textMuted;

    return Semantics(
      button: true,
      selected: isActive,
      label: label,
      excludeSemantics: true, // The tab is read once, not icon then text.
      onTap: () => _handleTap(context, index),
      child: GestureDetector(
        onTap: () => _handleTap(context, index),
        behavior: HitTestBehavior.opaque, // Makes the whole area clickable
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 72, minHeight: 48),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // The active tab sits in a light terracotta pill.
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOutCubic,
                width: 64,
                height: 32,
                decoration: BoxDecoration(
                  color: isActive
                      ? AppColors.primaryLight
                      : AppColors.transparent,
                  borderRadius: BorderRadius.circular(16),
                ),
                alignment: Alignment.center,
                child: CampusIcon(
                  icon,
                  color: color,
                  knockoutColor: AppColors.primaryLight,
                  active: isActive,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontSize: 12,
                  fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
