import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/widgets/status_badge.dart';

void main() {
  Future<void> pump(WidgetTester tester, StatusBadge badge) =>
      tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: Center(child: badge)),
        ),
      );

  BoxDecoration decoration(WidgetTester tester) =>
      tester
              .widget<Container>(
                find.descendant(
                  of: find.byType(StatusBadge),
                  matching: find.byType(Container),
                ),
              )
              .decoration!
          as BoxDecoration;

  testWidgets('shows the icon and label on a neutral ground', (tester) async {
    await pump(
      tester,
      const StatusBadge(icon: Icons.visibility_off_outlined, label: 'Hidden'),
    );

    expect(find.text('Hidden'), findsOneWidget);
    expect(find.byIcon(Icons.visibility_off_outlined), findsOneWidget);
    expect(decoration(tester).color, AppColors.surfaceLight);
    expect(
      tester.widget<Text>(find.text('Hidden')).style!.color,
      AppColors.textPrimary,
    );
  });

  testWidgets('highlighted uses the brand tint', (tester) async {
    await pump(
      tester,
      const StatusBadge(
        icon: Icons.push_pin_outlined,
        label: 'Pinned',
        highlighted: true,
      ),
    );

    expect(decoration(tester).color, AppColors.primaryLight);
    expect(
      tester.widget<Text>(find.text('Pinned')).style!.color,
      AppColors.primaryDark,
    );
  });
}
