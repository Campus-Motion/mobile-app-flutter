import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/constants/typography.dart';

/// Date block of a feed event: day number over the short weekday. Solid
/// terracotta for Campus Motion events, light terracotta for events relayed
/// from Strava.
class EventDateTile extends StatelessWidget {
  const EventDateTile({super.key, required this.date, this.relayed = false});

  final DateTime date;
  final bool relayed;

  @override
  Widget build(BuildContext context) {
    final local = date.toLocal();
    final foreground = relayed ? AppColors.primaryDark : AppColors.onPrimary;
    return Container(
      width: 56,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
      decoration: BoxDecoration(
        color: relayed ? AppColors.primaryLight : AppColors.primaryDark,
        borderRadius: BorderRadius.circular(14),
      ),
      // Keeps the 56 px block and shrinks the text at large text sizes
      // rather than wrapping it.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${local.day}',
              style: AppType.display(
                24,
                color: foreground,
                weight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              DateFormat('EEE').format(local).toUpperCase(),
              style: TextStyle(
                color: foreground,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
