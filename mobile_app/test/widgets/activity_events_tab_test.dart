import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/event.dart';
import 'package:mobile_app/widgets/activity_events_tab.dart';
import 'package:mobile_app/widgets/empty_state.dart';
import 'package:mobile_app/widgets/error_state.dart';
import 'package:mobile_app/widgets/event_preview_card.dart';
import 'package:mobile_app/widgets/loading_state.dart';

void main() {
  Event buildEvent({
    required int id,
    required String title,
    required DateTime start,
  }) => Event(
    id: id,
    title: title,
    body: 'Campus event',
    location: 'EPFL Rolex',
    startTime: start,
    endTime: start.add(const Duration(hours: 1)),
    participantCount: 12,
    userId: 1,
    createdAt: DateTime(2026, 12, 1),
  );

  Widget buildTab({
    bool isLoading = false,
    String? errorMessage,
    List<Event> upcomingEvents = const [],
    List<Event> pastEvents = const [],
    VoidCallback? onRetry,
    ValueChanged<int>? onEventTap,
    VoidCallback? onFindEvents,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: ActivityEventsTab(
          isLoading: isLoading,
          errorMessage: errorMessage,
          upcomingEvents: upcomingEvents,
          pastEvents: pastEvents,
          onRetry: onRetry ?? () {},
          onEventTap: onEventTap ?? (_) {},
          onFindEvents: onFindEvents ?? () {},
        ),
      ),
    );
  }

  group('ActivityEventsTab', () {
    testWidgets('shows LoadingState when loading', (tester) async {
      await tester.pumpWidget(buildTab(isLoading: true));
      expect(find.byType(LoadingState), findsOneWidget);
    });

    testWidgets('shows ErrorState and invokes onRetry', (tester) async {
      var retried = 0;
      await tester.pumpWidget(
        buildTab(
          errorMessage: 'Could not load events',
          onRetry: () => retried++,
        ),
      );

      expect(find.byType(ErrorState), findsOneWidget);
      await tester.tap(find.text('Retry'));
      expect(retried, 1);
    });

    testWidgets(
      'shows EmptyState when no upcoming events and triggers Find events',
      (tester) async {
        var browsed = 0;
        await tester.pumpWidget(buildTab(onFindEvents: () => browsed++));

        expect(find.byType(EmptyState), findsOneWidget);
        expect(find.text('No upcoming events'), findsOneWidget);
        expect(find.text('Past events'), findsNothing);

        await tester.tap(find.text('Find events'));
        expect(browsed, 1);
      },
    );

    testWidgets(
      'renders upcoming and past EventPreviewCards and forwards taps',
      (tester) async {
        final tappedIds = <int>[];
        final upcoming = buildEvent(
          id: 101,
          title: 'Campus 5K Run',
          start: DateTime.now().add(const Duration(days: 2)),
        );
        final past = buildEvent(
          id: 102,
          title: 'Autumn Trail Session',
          start: DateTime.now().subtract(const Duration(days: 5)),
        );

        await tester.pumpWidget(
          buildTab(
            upcomingEvents: [upcoming],
            pastEvents: [past],
            onEventTap: tappedIds.add,
          ),
        );

        expect(find.text('My upcoming events'), findsOneWidget);
        expect(find.text('Past events'), findsOneWidget);
        expect(find.byType(EventPreviewCard), findsNWidgets(2));

        await tester.tap(find.text('Campus 5K Run'));
        await tester.tap(find.text('Autumn Trail Session'));
        expect(tappedIds, [101, 102]);
      },
    );
  });
}
