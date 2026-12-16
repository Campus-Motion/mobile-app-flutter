import 'package:flutter/material.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/widgets/activity_card.dart';

/// Rounded tile with the event's sport icon in its sport colour, or a
/// calendar icon in terracotta when the event has no sport.
class EventSportTile extends StatelessWidget {
  const EventSportTile({super.key, required this.sport, this.size = 32});

  final String? sport;
  final double size;

  @override
  Widget build(BuildContext context) {
    final hasSport = sport != null && sport!.isNotEmpty;
    final color = hasSport
        ? ActivityCard.getActivityColor(sport!)
        : AppColors.primary;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: Icon(
        hasSport ? ActivityCard.getActivityIcon(sport!) : Icons.event,
        color: color,
        size: size * 0.6,
      ),
    );
  }
}
