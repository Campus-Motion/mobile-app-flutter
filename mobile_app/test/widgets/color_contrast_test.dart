import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/widgets/app_button.dart';
import 'package:mobile_app/widgets/bottom_bar.dart';

/// Computes the WCAG 2.1 contrast ratio between [foreground] and [background].
double contrastRatio(Color foreground, Color background) {
  final l1 = foreground.computeLuminance();
  final l2 = background.computeLuminance();
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  const double wcagAaNormalText = 4.5;

  group('WCAG AA contrast for colour token pairs', () {
    final tokenPairs = <String, (Color, Color)>{
      'AppButton primary (white on primaryDark)': (
        AppColors.background,
        AppColors.primaryDark,
      ),
      'AppButton secondary (textPrimary on surfaceLight)': (
        AppColors.textPrimary,
        AppColors.surfaceLight,
      ),
      'AppButton danger (white on error)': (
        AppColors.background,
        AppColors.error,
      ),
      'AppButton outline (primaryDark on background)': (
        AppColors.primaryDark,
        AppColors.background,
      ),
      'Bottom bar active tab (primaryDark on cardBackground)': (
        AppColors.primaryDark,
        AppColors.cardBackground,
      ),
      'Bottom bar inactive tab (textMuted on cardBackground)': (
        AppColors.textMuted,
        AppColors.cardBackground,
      ),
      'Muted text on background (textMuted on background)': (
        AppColors.textMuted,
        AppColors.background,
      ),
      'Secondary text on background (textSecondary on background)': (
        AppColors.textSecondary,
        AppColors.background,
      ),
      'Primary dark text on primaryLight': (
        AppColors.primaryDark,
        AppColors.primaryLight,
      ),
      'Field text (onPrimary on primaryDark)': (
        AppColors.onPrimary,
        AppColors.primaryDark,
      ),
      'Joined pill (onPrimary on successDark)': (
        AppColors.onPrimary,
        AppColors.successDark,
      ),
      'Text on the warm ground (textPrimary on surfaceWarm)': (
        AppColors.textPrimary,
        AppColors.surfaceWarm,
      ),
      'Secondary text on the warm ground (textSecondary on surfaceWarm)': (
        AppColors.textSecondary,
        AppColors.surfaceWarm,
      ),
      'Headers on the warm ground (primaryDark on surfaceWarm)': (
        AppColors.primaryDark,
        AppColors.surfaceWarm,
      ),
    };

    for (final entry in tokenPairs.entries) {
      test('${entry.key} reaches at least $wcagAaNormalText:1', () {
        final (foreground, background) = entry.value;
        expect(
          contrastRatio(foreground, background),
          greaterThanOrEqualTo(wcagAaNormalText),
        );
      });
    }
  });

  group('Rendered widget contrast regression checks', () {
    for (final variant in AppButtonVariant.values) {
      testWidgets('AppButton.${variant.name} meets WCAG AA contrast', (
        tester,
      ) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              backgroundColor: AppColors.background,
              body: AppButton(
                text: 'Action',
                variant: variant,
                onPressed: () {},
              ),
            ),
          ),
        );

        final button = tester.widget<ElevatedButton>(
          find.byType(ElevatedButton),
        );
        final label = tester.widget<Text>(find.text('Action'));
        final rawBg = button.style?.backgroundColor?.resolve(<WidgetState>{});
        final effectiveBg = (rawBg == null || rawBg.a == 0)
            ? AppColors.background
            : rawBg;
        final foreground = label.style?.color;

        expect(foreground, isNotNull);
        expect(
          contrastRatio(foreground!, effectiveBg),
          greaterThanOrEqualTo(wcagAaNormalText),
        );
      });
    }

    testWidgets('CampusMotionBottomBar active and inactive tabs meet AA', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            bottomNavigationBar: CampusMotionBottomBar(currentIndex: 0),
          ),
        ),
      );

      final barContainer = tester.widget<Container>(
        find
            .descendant(
              of: find.byType(CampusMotionBottomBar),
              matching: find.byType(Container),
            )
            .first,
      );
      final decoration = barContainer.decoration! as BoxDecoration;
      final background = decoration.color!;

      final activeLabel = tester.widget<Text>(find.text('Home'));
      final inactiveLabel = tester.widget<Text>(find.text('Sport'));

      expect(
        contrastRatio(activeLabel.style!.color!, background),
        greaterThanOrEqualTo(wcagAaNormalText),
      );
      expect(
        contrastRatio(inactiveLabel.style!.color!, background),
        greaterThanOrEqualTo(wcagAaNormalText),
      );
    });
  });
}
