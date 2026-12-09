import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/models/event.dart';
import 'package:mobile_app/models/organization.dart';
import 'package:mobile_app/widgets/event_preview_card.dart';
import 'package:mobile_app/widgets/section_header.dart';
import 'package:mobile_app/widgets/source_badge.dart';

Event _event({
  String title = 'Campus Fun Run',
  EventSource source = EventSource.campusMotion,
  OrganizationSummary? organization,
  bool isPinned = false,
  String? location,
}) => Event(
  id: 42,
  title: title,
  body: '5 km loop around the lake',
  startTime: DateTime(2026, 10, 12, 18, 30),
  endTime: DateTime(2026, 10, 12, 19, 30),
  participantCount: 12,
  createdAt: DateTime(2026, 10, 1),
  source: source,
  organization: organization,
  isPinned: isPinned,
  location: location,
);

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
      expect(find.text('Oct 12, 18:30'), findsOneWidget);
      expect(find.byIcon(Icons.event), findsOneWidget);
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
  });

  group('SectionHeader', () {
    testWidgets('renders its title', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: SectionHeader(title: 'Latest News')),
        ),
      );

      expect(find.text('Latest News'), findsOneWidget);
    });

    testWidgets('renders optional trailing widget alongside title', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 320,
              child: SectionHeader(
                title: 'Upcoming Events',
                trailing: TextButton(
                  onPressed: () {},
                  child: const Text('See all events'),
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Upcoming Events'), findsOneWidget);
      expect(find.text('See all events'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
