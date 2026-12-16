import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/widgets/rise.dart';

Widget _wrap({required bool reduceMotion}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduceMotion),
    child: const Scaffold(
      body: Align(
        alignment: Alignment.topLeft,
        child: Rise(order: 1, child: SizedBox(width: 10, height: 10)),
      ),
    ),
  ),
);

void main() {
  testWidgets('Rise lifts its child into place', (tester) async {
    await tester.pumpWidget(_wrap(reduceMotion: false));
    final start = tester.getTopLeft(find.byType(SizedBox).last);
    expect(start.dy, greaterThan(0));

    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byType(SizedBox).last).dy, 0);
  });

  testWidgets('Rise stays still when the user reduced motion', (tester) async {
    await tester.pumpWidget(_wrap(reduceMotion: true));
    expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
    expect(tester.getTopLeft(find.byType(SizedBox).last).dy, 0);
  });
}
