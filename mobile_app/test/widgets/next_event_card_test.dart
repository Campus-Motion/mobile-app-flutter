import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/event.dart';
import 'package:mobile_app/models/organization.dart';
import 'package:mobile_app/widgets/app_button.dart';
import 'package:mobile_app/widgets/next_event_card.dart';

final _now = DateTime(2026, 12, 16, 15, 20);

Event _event({EventSource source = EventSource.campusMotion}) {
  final start = DateTime(2026, 12, 16, 18, 0);
  return Event(
    id: 7,
    title: 'Sunset Lake Trail Run',
    body: '',
    startTime: start,
    endTime: start.add(const Duration(hours: 1)),
    location: 'Lake shore',
    distanceM: 8000,
    sport: 'running',
    participantCount: 9,
    createdAt: DateTime(2026, 12, 1),
    source: source,
    organization: source == EventSource.strava
        ? const OrganizationSummary(id: 3, name: 'Lausanne Runners')
        : null,
  );
}

Widget _wrap(Widget card, {double textScale = 1, double width = 360}) =>
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: Scaffold(
          body: SingleChildScrollView(
            child: SizedBox(width: width, child: card),
          ),
        ),
      ),
    );

void main() {
  test('timeToStart counts hours within a day, then days', () {
    final start = DateTime(2026, 12, 16, 18, 0);
    expect(NextEventCard.timeToStart(start, now: _now), '2h40');
    expect(
      NextEventCard.timeToStart(
        start,
        now: start.add(const Duration(minutes: 1)),
      ),
      'Now',
    );
    expect(
      NextEventCard.timeToStart(DateTime(2026, 12, 19, 9), now: _now),
      'In 3 days',
    );
    expect(
      NextEventCard.timeToStart(DateTime(2027, 1, 20, 9), now: _now),
      '20 Jan',
    );
  });

  testWidgets('shows the event and calls onJoin and onOpen', (tester) async {
    var joins = 0;
    var opens = 0;
    await tester.pumpWidget(
      _wrap(
        NextEventCard(
          event: _event(),
          joined: false,
          joining: false,
          onJoin: () => joins++,
          onOpen: () => opens++,
          now: _now,
        ),
      ),
    );

    expect(find.text('Sunset Lake Trail Run'), findsOneWidget);
    expect(find.text('Today, 18:00 · Lake shore · 8.0 km'), findsOneWidget);
    expect(find.text('9 going'), findsOneWidget);
    expect(find.text('2h40'), findsOneWidget);
    expect(find.text('TO START'), findsOneWidget);

    await tester.tap(find.text('Join'));
    expect(joins, 1);
    await tester.tap(find.text('Sunset Lake Trail Run'));
    expect(opens, 1);
  });

  testWidgets('shows Join as loading while the join state is unknown', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        NextEventCard(
          event: _event(),
          joined: null,
          joining: false,
          onJoin: () {},
          onOpen: () {},
          now: _now,
        ),
      ),
    );
    expect(tester.widget<AppButton>(find.byType(AppButton)).isLoading, isTrue);
  });

  testWidgets('shows the joined pill once joined', (tester) async {
    await tester.pumpWidget(
      _wrap(
        NextEventCard(
          event: _event(),
          joined: true,
          joining: false,
          onJoin: () {},
          onOpen: () {},
          now: _now,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('You are in'), findsOneWidget);
    expect(find.text('Join'), findsNothing);
  });

  testWidgets('offers View event and the club for relayed events', (
    tester,
  ) async {
    var opens = 0;
    await tester.pumpWidget(
      _wrap(
        NextEventCard(
          event: _event(source: EventSource.strava),
          joined: null,
          joining: false,
          onJoin: () {},
          onOpen: () => opens++,
          now: _now,
        ),
      ),
    );
    expect(find.text('Lausanne Runners'), findsOneWidget);
    expect(find.textContaining('going'), findsNothing);
    expect(find.text('Join'), findsNothing);
    await tester.tap(find.text('View event'));
    expect(opens, 1);
  });

  testWidgets('fits at 320 px with 2x text', (tester) async {
    for (final joined in [false, true]) {
      await tester.pumpWidget(
        _wrap(
          NextEventCard(
            event: _event(),
            joined: joined,
            joining: false,
            onJoin: () {},
            onOpen: () {},
            now: _now,
          ),
          textScale: 2,
          width: 320,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
}
