import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/models/event.dart';
import 'package:mobile_app/models/organization.dart';
import 'package:mobile_app/widgets/event_preview_card.dart';
import 'package:mobile_app/widgets/event_sport_tile.dart';
import 'package:mobile_app/widgets/source_badge.dart';

Event _event({
  String title = 'Campus Fun Run',
  DateTime? startTime,
  DateTime? endTime,
  EventSource source = EventSource.campusMotion,
  OrganizationSummary? organization,
  bool isPinned = false,
  String? location,
}) {
  final start = startTime ?? DateTime(2026, 10, 12, 18, 30);
  return Event(
    id: 42,
    title: title,
    body: '5 km loop around the lake',
    startTime: start,
    endTime: endTime ?? start.add(const Duration(hours: 1)),
    participantCount: 12,
    createdAt: DateTime(2026, 10, 1),
    source: source,
    organization: organization,
    isPinned: isPinned,
    location: location,
  );
}

Widget _wrap(Widget child) => MaterialApp(
  home: Scaffold(
    body: Center(
      child: SizedBox(height: EventPreviewCard.size, child: child),
    ),
  ),
);

void main() {
  group('EventPreviewCard', () {
    testWidgets('renders title, formatted start time and icon', (tester) async {
      await tester.pumpWidget(_wrap(EventPreviewCard(event: _event())));

      expect(find.text('Campus Fun Run'), findsOneWidget);
      expect(find.text('18:30'), findsOneWidget);
      expect(find.text('Mon 12 Oct · 12 going'), findsOneWidget);
      expect(find.byIcon(Icons.event), findsOneWidget);
    });

    testWidgets('shows the sport tile with the time and a countdown or date', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(EventPreviewCard(event: _event(), now: DateTime(2026, 10, 9))),
      );
      expect(find.byType(EventSportTile), findsOneWidget);
      expect(find.text('18:30'), findsOneWidget);
      expect(find.text('In 3 days · 12 going'), findsOneWidget);

      await tester.pumpWidget(
        _wrap(EventPreviewCard(event: _event(), now: DateTime(2026, 9, 1))),
      );
      expect(find.text('Mon 12 Oct · 12 going'), findsOneWidget);
    });

    testWidgets('leaves out the going count for events relayed from Strava', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          EventPreviewCard(
            event: _event(source: EventSource.strava),
            now: DateTime(2026, 9, 1),
          ),
        ),
      );
      expect(find.text('Mon 12 Oct'), findsOneWidget);
      expect(find.textContaining('going'), findsNothing);
    });

    testWidgets('shows the whole start time at 1x and 2x text', (tester) async {
      for (final scale in [1.0, 2.0]) {
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: Scaffold(
                body: Center(
                  child: SizedBox(
                    height: EventPreviewCard.size,
                    child: EventPreviewCard(event: _event()),
                  ),
                ),
              ),
            ),
          ),
        );

        // Painted bounds, after any scale-down: between the sport tile and
        // the card's inner right edge (12 margin + 12 padding).
        final time = find.text('18:30');
        final card = find.byType(EventPreviewCard);
        expect(
          tester.getTopLeft(time).dx,
          greaterThanOrEqualTo(
            tester.getTopRight(find.byType(EventSportTile)).dx,
          ),
        );
        expect(
          tester.getTopRight(time).dx,
          lessThanOrEqualTo(tester.getTopRight(card).dx - 24 + 0.01),
        );
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('invokes onTap when tapped', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        _wrap(EventPreviewCard(event: _event(), onTap: () => tapped = true)),
      );

      await tester.tap(find.byType(EventPreviewCard));
      expect(tapped, isTrue);
    });

    testWidgets('long titles are ellipsized without overflow', (tester) async {
      await tester.pumpWidget(
        _wrap(
          EventPreviewCard(
            event: _event(
              title:
                  'A very long event title that should never overflow the fixed tile',
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'fullWidth mode renders organization, pin icon, location and Strava badge',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 320,
                child: EventPreviewCard(
                  fullWidth: true,
                  event: _event(
                    title: 'Sunday Long Run',
                    source: EventSource.strava,
                    organization: const OrganizationSummary(
                      id: 1,
                      name: 'Lakeside Runners',
                    ),
                    isPinned: true,
                    location: 'Centre Sportif Dorigny',
                  ),
                ),
              ),
            ),
          ),
        );

        expect(find.text('Sunday Long Run'), findsOneWidget);
        expect(find.text('Lakeside Runners'), findsOneWidget);
        expect(find.text('LR'), findsOneWidget);
        expect(
          tester.widget<Text>(find.text('LR')).style?.color,
          AppColors.primaryDark,
        );
        expect(find.text('via Strava'), findsOneWidget);
        expect(find.byType(SourceBadge), findsOneWidget);
        expect(find.byIcon(Icons.push_pin), findsOneWidget);
        expect(find.text('Centre Sportif Dorigny'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('fullWidth Campus Motion event omits Strava badge and pin', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 320,
              child: EventPreviewCard(fullWidth: true, event: _event()),
            ),
          ),
        ),
      );

      expect(find.text('Campus Motion'), findsOneWidget);
      expect(find.byType(SourceBadge), findsNothing);
      expect(find.byIcon(Icons.push_pin), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('full-width card shows a footer below the details', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 320,
              child: EventPreviewCard(
                fullWidth: true,
                event: _event(),
                footer: const Text('Admin actions'),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Admin actions'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Admin actions')).dy,
        greaterThan(tester.getBottomLeft(find.text('Campus Fun Run')).dy),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'shows the countdown for Today, Tomorrow, In 3 days, and In 7 days',
      (tester) async {
        final now = DateTime(2026, 10, 12, 10, 0);
        final cases = <(DateTime, String)>[
          (DateTime(2026, 10, 12, 18, 30), 'Today'),
          (DateTime(2026, 10, 13, 8, 0), 'Tomorrow'),
          (DateTime(2026, 10, 15, 18, 30), 'In 3 days'),
          (DateTime(2026, 10, 19, 18, 30), 'In 7 days'),
        ];

        for (final (startTime, expectedLabel) in cases) {
          await tester.pumpWidget(
            _wrap(
              EventPreviewCard(
                event: _event(startTime: startTime),
                now: now,
              ),
            ),
          );

          expect(find.text('$expectedLabel · 12 going'), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets(
      'fits inside EventPreviewCard.size with long 2-line title and countdown at 1.3x text scale',
      (tester) async {
        final now = DateTime(2026, 10, 12, 10, 0);
        for (final startTime in [
          DateTime(2026, 10, 13, 8, 0),
          DateTime(2026, 10, 19, 18, 30),
        ]) {
          await tester.pumpWidget(
            MaterialApp(
              home: MediaQuery(
                data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
                child: Scaffold(
                  body: Center(
                    child: SizedBox(
                      height: EventPreviewCard.size,
                      child: EventPreviewCard(
                        event: _event(
                          title:
                              'Evening Campus Endurance Relay and Sprint Challenge',
                          startTime: startTime,
                        ),
                        now: now,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );

          expect(find.byType(EventSportTile), findsOneWidget);
          expect(
            find.textContaining(RegExp(r'^(Tomorrow|In 7 days) · 12 going$')),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets(
      'preserves at least one full title line with countdown at 2.0x text scale',
      (tester) async {
        const longTitle = 'Evening Campus Endurance Relay and Sprint Challenge';
        final now = DateTime(2026, 10, 12, 10, 0);

        for (final startTime in [
          DateTime(2026, 10, 12, 18, 30),
          DateTime(2026, 10, 13, 8, 0),
          DateTime(2026, 10, 19, 18, 30),
        ]) {
          await tester.pumpWidget(
            MaterialApp(
              home: MediaQuery(
                data: const MediaQueryData(textScaler: TextScaler.linear(2.0)),
                child: Scaffold(
                  body: Center(
                    child: SizedBox(
                      height: EventPreviewCard.size,
                      child: EventPreviewCard(
                        event: _event(title: longTitle, startTime: startTime),
                        now: now,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );

          final titleFinder = find.text(longTitle);
          final titleSize = tester.getSize(titleFinder);
          final slotFinder = find.ancestor(
            of: titleFinder,
            matching: find.byType(Expanded),
          );
          final slotSize = tester.getSize(slotFinder.first);

          expect(find.byType(EventSportTile), findsOneWidget);
          expect(titleSize.height, greaterThanOrEqualTo(14 * 2.0 * 1.2));
          expect(slotSize.height, greaterThanOrEqualTo(titleSize.height));
          expect(
            find.textContaining(
              RegExp(r'^(Today|Tomorrow|In 7 days) · 12 going$'),
            ),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets(
      'omits the countdown for past events and events more than 7 days away',
      (tester) async {
        final now = DateTime(2026, 10, 12, 10, 0);

        for (final startTime in [
          DateTime(2026, 10, 12, 8, 0),
          DateTime(2026, 10, 11, 18, 30),
          DateTime(2026, 10, 20, 18, 30),
        ]) {
          await tester.pumpWidget(
            _wrap(
              EventPreviewCard(
                event: _event(startTime: startTime),
                now: now,
              ),
            ),
          );

          expect(find.textContaining('Today'), findsNothing);
          expect(find.textContaining('Tomorrow'), findsNothing);
          expect(find.textContaining('In '), findsNothing);
          expect(tester.takeException(), isNull);
        }
      },
    );
  });

  group('EventPreviewCard.formatRelativeCountdown', () {
    test('returns Today for later today and exact same instant', () {
      final now = DateTime(2026, 10, 12, 10, 0);
      expect(
        EventPreviewCard.formatRelativeCountdown(
          DateTime(2026, 10, 12, 18, 30),
          now: now,
        ),
        'Today',
      );
      expect(EventPreviewCard.formatRelativeCountdown(now, now: now), 'Today');
    });

    test('returns null for past events including earlier today', () {
      final now = DateTime(2026, 10, 12, 10, 0);
      expect(
        EventPreviewCard.formatRelativeCountdown(
          DateTime(2026, 10, 12, 9, 59),
          now: now,
        ),
        isNull,
      );
      expect(
        EventPreviewCard.formatRelativeCountdown(
          DateTime(2026, 10, 11, 18, 30),
          now: now,
        ),
        isNull,
      );
    });

    test('returns Tomorrow across calendar day and DST boundaries', () {
      // Late night to early morning (< 24 hours away, still next calendar day)
      expect(
        EventPreviewCard.formatRelativeCountdown(
          DateTime(2026, 10, 13, 6, 0),
          now: DateTime(2026, 10, 12, 23, 30),
        ),
        'Tomorrow',
      );
      // Spring forward DST transition
      expect(
        EventPreviewCard.formatRelativeCountdown(
          DateTime(2026, 3, 30, 8, 0),
          now: DateTime(2026, 3, 29, 10, 0),
        ),
        'Tomorrow',
      );
      // Fall back DST transition
      expect(
        EventPreviewCard.formatRelativeCountdown(
          DateTime(2026, 10, 26, 8, 0),
          now: DateTime(2026, 10, 25, 10, 0),
        ),
        'Tomorrow',
      );
    });

    test('returns In N days for 2 to 7 days away and null for 8 days away', () {
      final now = DateTime(2026, 10, 12, 10, 0);
      expect(
        EventPreviewCard.formatRelativeCountdown(
          DateTime(2026, 10, 14, 18, 30),
          now: now,
        ),
        'In 2 days',
      );
      expect(
        EventPreviewCard.formatRelativeCountdown(
          DateTime(2026, 10, 19, 23, 0),
          now: now,
        ),
        'In 7 days',
      );
      expect(
        EventPreviewCard.formatRelativeCountdown(
          DateTime(2026, 10, 20, 0, 0),
          now: now,
        ),
        isNull,
      );
    });

    test('handles year boundaries and UTC startTime values', () {
      expect(
        EventPreviewCard.formatRelativeCountdown(
          DateTime(2027, 1, 1, 9, 0),
          now: DateTime(2026, 12, 30, 14, 0),
        ),
        'In 2 days',
      );

      final localTarget = DateTime(2026, 10, 15, 12, 0);
      expect(
        EventPreviewCard.formatRelativeCountdown(
          localTarget.toUtc(),
          now: DateTime(2026, 10, 12, 10, 0),
        ),
        'In 3 days',
      );
    });
  });
}
