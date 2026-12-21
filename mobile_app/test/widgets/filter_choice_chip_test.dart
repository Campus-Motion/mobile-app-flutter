import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/widgets/filter_choice_chip.dart';

void main() {
  Future<void> pump(WidgetTester tester, FilterChoiceChip chip) =>
      tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: Center(child: chip)),
        ),
      );

  testWidgets('a selected chip is solid primaryDark with white text', (
    tester,
  ) async {
    await pump(
      tester,
      FilterChoiceChip(label: 'Active', selected: true, onSelected: () {}),
    );

    final chip = tester.widget<ChoiceChip>(find.byType(ChoiceChip));
    expect(chip.selected, isTrue);
    expect(chip.selectedColor, AppColors.primaryDark);
    expect(
      tester.widget<Text>(find.text('Active')).style!.color,
      AppColors.background,
    );
  });

  testWidgets('tapping an unselected chip calls onSelected', (tester) async {
    var taps = 0;
    await pump(
      tester,
      FilterChoiceChip(
        label: 'Paused',
        selected: false,
        onSelected: () => taps++,
      ),
    );

    expect(
      tester.widget<Text>(find.text('Paused')).style!.color,
      AppColors.textPrimary,
    );
    await tester.tap(find.text('Paused'));
    expect(taps, 1);
  });
}
