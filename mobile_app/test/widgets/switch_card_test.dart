import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/widgets/switch_card.dart';

void main() {
  Widget host({required bool value, ValueChanged<bool>? onChanged}) {
    return MaterialApp(
      home: Scaffold(
        body: SwitchCard(
          title: 'Record my route',
          subtitle: 'Uses your phone location',
          value: value,
          onChanged: onChanged,
        ),
      ),
    );
  }

  testWidgets('shows title and subtitle and reports a toggle', (tester) async {
    bool? toggled;
    await tester.pumpWidget(host(value: false, onChanged: (v) => toggled = v));

    expect(find.text('Record my route'), findsOneWidget);
    expect(find.text('Uses your phone location'), findsOneWidget);

    await tester.tap(find.byType(SwitchListTile));
    expect(toggled, isTrue);
  });

  testWidgets('is disabled when onChanged is null', (tester) async {
    await tester.pumpWidget(host(value: true));

    final tile = tester.widget<SwitchListTile>(find.byType(SwitchListTile));
    expect(tile.value, isTrue);
    expect(tile.onChanged, isNull);
  });
}
