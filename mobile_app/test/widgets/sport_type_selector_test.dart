import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/constants/activity_types.dart';
import 'package:mobile_app/widgets/sport_type_selector.dart';

Widget _wrap(Widget child) => MaterialApp(
  home: Scaffold(body: Center(child: child)),
);

void main() {
  group('SportTypeSelector', () {
    testWidgets(
      'renders the six harmonized sport pills in canonical order without climbing',
      (tester) async {
        await tester.pumpWidget(
          _wrap(SportTypeSelector(selectedType: 'run', onSelected: (_) {})),
        );

        expect(SportTypeSelector.sportTypes, const [
          'run',
          'cycle',
          'walk',
          'hike',
          'swim',
          'other',
        ]);
        expect(
          find.byKey(const ValueKey<String>('sport_pill_climbing')),
          findsNothing,
        );
        expect(find.text('Climbing'), findsNothing);

        double previousLeft = -1;
        for (final type in ActivityType.values) {
          final pillFinder = find.byKey(
            ValueKey<String>('sport_pill_${type.key}'),
          );
          expect(pillFinder, findsOneWidget);
          expect(find.text(type.label), findsOneWidget);
          expect(find.byIcon(type.icon), findsOneWidget);

          final left = tester.getTopLeft(pillFinder).dx;
          expect(
            left,
            greaterThan(previousLeft),
            reason: '${type.key} pill should appear after previous pill',
          );
          previousLeft = left;
        }
      },
    );

    testWidgets('invokes onSelected with tapped sport key', (tester) async {
      String? pickedType;

      await tester.pumpWidget(
        _wrap(
          SportTypeSelector(
            selectedType: 'run',
            onSelected: (type) => pickedType = type,
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey<String>('sport_pill_cycle')));
      await tester.pump();
      expect(pickedType, 'cycle');

      final otherPill = find.byKey(const ValueKey<String>('sport_pill_other'));
      await tester.ensureVisible(otherPill);
      await tester.pumpAndSettle();
      await tester.tap(otherPill);
      await tester.pump();
      expect(pickedType, 'other');
    });

    testWidgets('does not invoke onSelected when disabled', (tester) async {
      String? pickedType;

      await tester.pumpWidget(
        _wrap(
          SportTypeSelector(
            selectedType: 'run',
            enabled: false,
            onSelected: (type) => pickedType = type,
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey<String>('sport_pill_walk')));
      await tester.pump();
      expect(pickedType, isNull);
    });

    testWidgets('every interactive sport pill meets 48x48 minimum tap target', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(SportTypeSelector(selectedType: 'run', onSelected: (_) {})),
      );

      for (final type in SportTypeSelector.sportTypes) {
        final pillFinder = find.byKey(ValueKey<String>('sport_pill_$type'));
        final size = tester.getSize(pillFinder);
        expect(
          size.width,
          greaterThanOrEqualTo(48.0),
          reason: '$type pill width should be at least 48',
        );
        expect(
          size.height,
          greaterThanOrEqualTo(48.0),
          reason: '$type pill height should be at least 48',
        );
      }
    });
  });
}
