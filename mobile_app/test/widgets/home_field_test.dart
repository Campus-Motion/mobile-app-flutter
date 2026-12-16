import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/event.dart';
import 'package:mobile_app/widgets/home_field.dart';

Event _event(int id, {int going = 0, double? distanceM}) {
  final start = DateTime(2026, 12, 17, 18);
  return Event(
    id: id,
    title: 'Event $id',
    body: '',
    startTime: start,
    endTime: start.add(const Duration(hours: 1)),
    distanceM: distanceM,
    participantCount: going,
    createdAt: DateTime(2026, 12, 1),
  );
}

Widget _wrap(HomeWeekFigures? figures, {double textScale = 1}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(
      disableAnimations: true,
      textScaler: TextScaler.linear(textScale),
    ),
    child: Scaffold(
      body: SizedBox(width: 320, child: HomeField(figures: figures)),
    ),
  ),
);

void main() {
  test('HomeWeekFigures.of totals events, sign-ups and km', () {
    final figures = HomeWeekFigures.of([
      _event(1, going: 3, distanceM: 5000),
      _event(2, going: 4, distanceM: 2500),
      _event(3),
    ]);
    expect(figures.events, 3);
    expect(figures.signUps, 7);
    expect(figures.km, 7.5);
    expect(figures.capped, isFalse);
  });

  testWidgets('shows the week figures', (tester) async {
    await tester.pumpWidget(
      _wrap(const HomeWeekFigures(events: 4, signUps: 1, km: 12.5)),
    );

    expect(find.text('This week on campus'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('events'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    expect(find.text('sign-up'), findsOneWidget);
    expect(find.text('12.5'), findsOneWidget);
    expect(find.text('km of routes'), findsOneWidget);
  });

  testWidgets('marks capped totals with a plus', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const HomeWeekFigures(events: 100, signUps: 1, km: 0, capped: true),
      ),
    );

    expect(find.text('100+'), findsOneWidget);
    expect(find.text('1+'), findsOneWidget);
    expect(find.text('sign-ups'), findsOneWidget);
  });

  testWidgets('keeps its height and shows no figures while they are null', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(const HomeWeekFigures(events: 4, signUps: 2, km: 3)),
    );
    final withFigures = tester.getSize(find.byType(HomeField)).height;

    await tester.pumpWidget(_wrap(null));
    expect(find.text('km of routes'), findsNothing);
    expect(find.text('0'), findsNothing);
    expect(tester.getSize(find.byType(HomeField)).height, withFigures);
  });

  testWidgets('fits at 320 px with 2x text', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const HomeWeekFigures(events: 100, signUps: 999, km: 123.4),
        textScale: 2,
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
