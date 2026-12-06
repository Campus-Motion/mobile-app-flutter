import 'package:flutter/material.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/models/loop_route.dart';
import 'package:mobile_app/models/planned_route.dart';
import 'package:mobile_app/widgets/app_card.dart';

/// Pre-workout card for choosing between a free workout and route selection.
/// In route selection mode it shows the distance slider and hosts [child], the
/// route suggestions for that distance.
class LoopRouteCard extends StatelessWidget {
  final bool isLoopMode;
  final double targetDistanceKm;
  final bool isBusy;
  final ValueChanged<bool> onModeChanged;
  final ValueChanged<double> onDistanceChanged;
  final Widget? child;

  const LoopRouteCard({
    super.key,
    required this.isLoopMode,
    required this.targetDistanceKm,
    this.isBusy = false,
    required this.onModeChanged,
    required this.onDistanceChanged,
    this.child,
  });

  @override
  Widget build(BuildContext context) {
    final clampedDistance = LoopRoute.clampDistanceKm(targetDistanceKm);

    return AppCard(
      margin: EdgeInsets.zero,
      padding: EdgeInsets.all(isLoopMode ? 16 : 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: _buildModeOption(
                  key: const ValueKey<String>('mode_free_workout'),
                  label: 'Free workout',
                  icon: Icons.near_me_outlined,
                  selected: !isLoopMode,
                  onTap: isBusy ? null : () => onModeChanged(false),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildModeOption(
                  key: const ValueKey<String>('mode_route_selection'),
                  label: 'Route selection',
                  icon: Icons.loop,
                  selected: isLoopMode,
                  onTap: isBusy ? null : () => onModeChanged(true),
                ),
              ),
            ],
          ),
          if (isLoopMode) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Target distance',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                Text(
                  '${clampedDistance.toStringAsFixed(1)} km',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
            Slider(
              key: const ValueKey<String>('loop_distance_slider'),
              value: clampedDistance,
              min: LoopRoute.minDistanceKm,
              max: LoopRoute.maxDistanceKm,
              divisions: 58,
              label: '${clampedDistance.toStringAsFixed(1)} km',
              activeColor: AppColors.primary,
              inactiveColor: AppColors.divider,
              onChanged: isBusy ? null : onDistanceChanged,
            ),
            const Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '1 km',
                  style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                ),
                Text(
                  '30 km',
                  style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                ),
              ],
            ),
            if (clampedDistance > PlannedRoute.maxDistanceKm) ...[
              const SizedBox(height: 12),
              Text(
                PlannedRoute.distanceLimitMessage,
                key: const ValueKey<String>('route_distance_limit'),
                style: const TextStyle(fontSize: 13, color: AppColors.error),
              ),
            ],
            if (child != null) ...[const SizedBox(height: 12), child!],
          ],
        ],
      ),
    );
  }

  Widget _buildModeOption({
    required Key key,
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback? onTap,
  }) {
    final backgroundColor = selected
        ? AppColors.primaryLight
        : AppColors.surfaceLight;
    final borderColor = selected ? AppColors.primary : AppColors.divider;
    final foregroundColor = selected
        ? AppColors.primary
        : AppColors.textSecondary;

    return Semantics(
      button: true,
      selected: selected,
      enabled: onTap != null,
      label: label,
      child: Material(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          key: key,
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: borderColor,
                  width: selected ? 1.5 : 1.0,
                ),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 18, color: foregroundColor),
                    const SizedBox(width: 6),
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: selected
                            ? FontWeight.bold
                            : FontWeight.w600,
                        color: foregroundColor,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
