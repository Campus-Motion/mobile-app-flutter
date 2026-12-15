import 'package:flutter/material.dart';
import 'package:mobile_app/constants/colors.dart';

/// Campus Motion type: Archivo everywhere, with a bold, slightly wide italic
/// for titles and figures that echoes the slanted logo.
class AppType {
  static const String family = 'Archivo';

  /// Titles and large figures: italic Archivo at [weight], 110% width.
  static TextStyle display(
    double size, {
    Color color = AppColors.textPrimary,
    FontWeight weight = FontWeight.w800,
    double height = 1.1,
  }) {
    return TextStyle(
      fontFamily: family,
      fontSize: size,
      fontStyle: FontStyle.italic,
      fontWeight: weight,
      height: height,
      color: color,
      // Archivo is a variable font: drive its axes explicitly.
      fontVariations: [
        FontVariation.weight(weight.value.toDouble()),
        const FontVariation.width(110),
      ],
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }
}
