import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/widgets/event_countdown_badge.dart';

void main() {
  group('EventCountdownBadge', () {
    testWidgets('renders schedule icon alongside label', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(child: EventCountdownBadge(label: 'Today')),
          ),
        ),
      );

      expect(find.byIcon(Icons.schedule), findsOneWidget);
      expect(find.text('Today'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'fits inside a 98 px width without overflow at 1.3x text scale',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
              child: const Scaffold(
                body: SizedBox(
                  width: 98,
                  child: EventCountdownBadge(label: 'In 7 days'),
                ),
              ),
            ),
          ),
        );

        expect(find.byIcon(Icons.schedule), findsOneWidget);
        expect(find.text('In 7 days'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
