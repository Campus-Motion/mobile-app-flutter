import 'package:flutter/material.dart';

class AppColors {
  // Brand Tokens
  static const Color primary = Color(0xFFDE7356);
  static const Color primaryLight = Color(0xFFFBECE8);
  static const Color primaryDark = Color(0xFFB54A2E);
  // Text, icons and lanes on the primaryDark field and on successDark.
  static const Color onPrimary = Colors.white;

  // Background & Surfaces
  static const Color background = Colors.white;
  static const Color surface = Colors.grey;
  static const Color surfaceLight = Color(0xFFF8F9FA);
  // Warm off-white ground under the terracotta field of the tab screens.
  static const Color surfaceWarm = Color(0xFFF6F2EF);
  static const Color cardBackground = Colors.white;
  static const Color divider = Color(0xFFEEEEEE);
  static const Color transparent = Colors.transparent;

  // Typography Tokens
  static const Color text = Colors.black;
  static const Color textPrimary = Color(0xFF1E1E1E);
  static const Color textSecondary = Color(0xFF6B6B6B);
  static const Color textMuted = Color(0xFF6B6B6B);

  // Status & Feedback Tokens
  static const Color success = Color(0xFF4CAF50);
  // Success text on light tints, and the joined pill behind onPrimary.
  static const Color successDark = Color(0xFF2E7D32);
  static const Color warning = Color(0xFFFFA000);
  static const Color error = Color(0xFFD32F2F);
  static const Color info = Color(0xFF1E88E5);

  // Activity Category Tokens (Used in Activity & Profile screens)
  static const Color activityRun = Colors.deepOrange;
  static const Color activityWalk = Color(0xFFEAB308);
  static const Color activityCycle = Colors.purple;
  static const Color activityHike = Colors.green;
  static const Color activitySwim = Colors.blue;
  static const Color activityDefault = Color(0xFF757575);

  // Trail / Pace Colormap Tokens (from Trail/onecourse.py)
  static const Color paceFast = Color(0xFF2DC653);
  static const Color paceMedium = Color(0xFFFFD166);
  static const Color paceSlow = Color(0xFFEF233C);

  // Shadow token: a warm brown at 9% so cards lift off the warm ground.
  static Color get shadow => const Color(0xFF5A2819).withValues(alpha: 0.09);
}
