import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/widgets/source_badge.dart';

void main() {
  testWidgets('SourceBadge renders via Strava label', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Center(child: SourceBadge())),
      ),
    );

    expect(find.text('via Strava'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
