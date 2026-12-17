import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/widgets/campus_icon.dart';

void main() {
  testWidgets('CampusIcon paints every type at rest and active', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Wrap(
            children: [
              for (final type in CampusIconType.values)
                for (final active in [false, true])
                  CampusIcon(type, color: Colors.red, active: active, size: 32),
            ],
          ),
        ),
      ),
    );

    expect(find.byType(CampusIcon), findsNWidgets(8));
    expect(
      tester.getSize(find.byType(CampusIcon).first),
      const Size.square(32),
    );
    expect(tester.takeException(), isNull);
  });
}
