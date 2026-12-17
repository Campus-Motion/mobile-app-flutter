import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/widgets/section_header.dart';

void main() {
  group('SectionHeader', () {
    testWidgets('renders title without trailing and keeps original layout', (
      tester,
    ) async {
      const padding = EdgeInsets.symmetric(horizontal: 24);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SectionHeader(title: 'Upcoming Events', padding: padding),
          ),
        ),
      );

      expect(find.text('Upcoming Events'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(SectionHeader),
          matching: find.byType(Row),
        ),
        findsNothing,
      );

      final paddingWidget = tester.widget<Padding>(
        find
            .descendant(
              of: find.byType(SectionHeader),
              matching: find.byType(Padding),
            )
            .first,
      );
      expect(paddingWidget.padding, padding);
    });

    testWidgets('renders trailing widget alongside title and fires tap', (
      tester,
    ) async {
      var tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SectionHeader(
              title: 'Upcoming Events',
              trailing: TextButton(
                onPressed: () => tapped = true,
                child: const Text('See all'),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Upcoming Events'), findsOneWidget);
      expect(find.text('See all'), findsOneWidget);
      // Title and action share one line when they fit.
      expect(
        tester.getCenter(find.text('See all')).dy,
        moreOrLessEquals(
          tester.getCenter(find.text('Upcoming Events')).dy,
          epsilon: 1,
        ),
      );

      await tester.tap(find.text('See all'));
      await tester.pump();
      expect(tapped, isTrue);
    });

    testWidgets('does not overflow on narrow screens with long title', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 320,
              child: SectionHeader(
                title:
                    'Very Long Section Title That Wraps Cleanly On Narrow Screens',
                trailing: TextButton(
                  onPressed: () {},
                  child: const Text('See all'),
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('See all'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('puts the action at the right edge in a centred column', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 320,
              child: Column(
                children: [
                  SectionHeader(
                    title: 'News',
                    trailing: TextButton(
                      onPressed: () {},
                      child: const Text('See all'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      expect(tester.getSize(find.byType(SectionHeader)).width, 320);
      expect(tester.getTopRight(find.byType(TextButton)).dx, 320);
    });

    testWidgets('moves the action under the title at 2x text', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: Scaffold(
              body: SizedBox(
                width: 320,
                child: SectionHeader(
                  title: 'More events',
                  trailing: TextButton(
                    onPressed: () {},
                    child: const Text('See all events'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      expect(
        tester.getTopLeft(find.text('See all events')).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(find.text('More events')).dy),
      );
      expect(tester.takeException(), isNull);
    });
  });
}
