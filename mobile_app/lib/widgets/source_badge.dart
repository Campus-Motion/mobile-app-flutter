import 'package:flutter/material.dart';
import 'package:mobile_app/constants/colors.dart';

/// Small "via Strava" chip on clubs and on events relayed from Strava.
class SourceBadge extends StatelessWidget {
  const SourceBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.surfaceLight,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.divider),
      ),
      child: const Text(
        'via Strava',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }
}
