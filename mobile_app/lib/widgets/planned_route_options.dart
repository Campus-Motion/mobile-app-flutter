import 'package:flutter/material.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/models/planned_route.dart';
import 'package:mobile_app/widgets/app_button.dart';
import 'package:mobile_app/widgets/route_map.dart';
import 'package:mobile_app/widgets/stat_item.dart';

/// Difficulty choice, a "Find routes" action and the suggested loops as a list
/// to pick from. Once a route is picked, only that route is shown, with its
/// path on a map.
///
/// Has no card of its own: it is meant to sit inside the loop route card.
class PlannedRouteOptions extends StatelessWidget {
  static const List<String> difficulties = ['easy', 'moderate', 'hard'];

  final String difficulty;
  final List<PlannedRoute> routes;
  final PlannedRoute? selectedRoute;
  final bool isLoading;
  final bool hasSearched;
  final String? errorMessage;
  final ValueChanged<String> onDifficultyChanged;
  final VoidCallback? onFindRoutes;
  final ValueChanged<PlannedRoute> onSelect;
  final VoidCallback onClearSelection;

  const PlannedRouteOptions({
    super.key,
    required this.difficulty,
    required this.routes,
    this.selectedRoute,
    this.isLoading = false,
    this.hasSearched = false,
    this.errorMessage,
    required this.onDifficultyChanged,
    this.onFindRoutes,
    required this.onSelect,
    required this.onClearSelection,
  });

  @override
  Widget build(BuildContext context) {
    final selected = selectedRoute;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final level in difficulties) _buildDifficultyChip(level),
          ],
        ),
        const SizedBox(height: 12),
        AppButton(
          text: 'Find routes',
          icon: Icons.directions_run,
          variant: AppButtonVariant.outline,
          isLoading: isLoading,
          onPressed: onFindRoutes,
        ),
        if (errorMessage != null) ...[
          const SizedBox(height: 12),
          Text(
            errorMessage!,
            style: const TextStyle(fontSize: 13, color: AppColors.error),
          ),
        ],
        if (hasSearched &&
            routes.isEmpty &&
            errorMessage == null &&
            !isLoading) ...[
          const SizedBox(height: 12),
          const Text(
            'No routes found. Try another distance.',
            style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
          ),
        ],
        if (selected != null) ...[
          const SizedBox(height: 12),
          _buildSelectedRoute(selected),
          const SizedBox(height: 12),
          RouteMap(
            key: ValueKey<String>('planned_route_map_${selected.id}'),
            plannedPath: selected.latLngPath,
            height: 220,
          ),
        ] else if (routes.isNotEmpty) ...[
          const SizedBox(height: 12),
          for (final route in routes) _buildRouteTile(route),
        ],
      ],
    );
  }

  Widget _buildDifficultyChip(String level) {
    final isSelected = level == difficulty;
    return ChoiceChip(
      key: ValueKey<String>('difficulty_$level'),
      label: Text(level[0].toUpperCase() + level.substring(1)),
      selected: isSelected,
      onSelected: isLoading ? null : (_) => onDifficultyChanged(level),
      selectedColor: AppColors.primaryLight,
      backgroundColor: AppColors.surfaceLight,
      side: BorderSide(
        color: isSelected ? AppColors.primary : AppColors.divider,
      ),
      labelStyle: TextStyle(
        fontSize: 13,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
        color: isSelected ? AppColors.primary : AppColors.textSecondary,
      ),
    );
  }

  Widget _buildRouteTile(PlannedRoute route) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.surfaceLight,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          key: ValueKey<String>('route_option_${route.id}'),
          borderRadius: BorderRadius.circular(14),
          onTap: () => onSelect(route),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.divider),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Route ${route.id}',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    Text(
                      '${route.lengthKm.toStringAsFixed(1)} km',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '+${route.gainM} m climb, '
                  'difficulty ${route.meanDifficulty.toStringAsFixed(2)}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSelectedRoute(PlannedRoute route) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.primaryLight,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.primary, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Route ${route.id} selected',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: StatItem(
                    label: 'Distance',
                    value: route.lengthKm.toStringAsFixed(1),
                    unit: 'km',
                  ),
                ),
              ),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: StatItem(
                    label: 'Climb',
                    value: '${route.gainM}',
                    unit: 'm',
                  ),
                ),
              ),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: StatItem(
                    label: 'Steepest',
                    value: route.maxGradePct.toStringAsFixed(0),
                    unit: '%',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextButton(
            key: const ValueKey<String>('route_choose_another'),
            onPressed: onClearSelection,
            child: const Text('Choose another route'),
          ),
        ],
      ),
    );
  }
}
