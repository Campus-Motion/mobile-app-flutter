import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/models/event.dart';
import 'package:mobile_app/screens/app/events/details.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';
import 'package:share_plus/share_plus.dart';

void main() {
  setUp(() async {
    MockDataService().requestOverride = null;
    ApiService.mockMode = true;
    await AuthService().enterDemoMode();
  });

  tearDown(() {
    MockDataService().requestOverride = null;
    ApiService.mockMode = false;
  });

  group('EventDetailsScreen Tests', () {
    testWidgets('shows error state when eventId is null', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: EventDetailsScreen(eventId: null)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Invalid or missing event ID.'), findsOneWidget);
      expect(find.text('Go Back'), findsOneWidget);
    });

    testWidgets('shows error state when eventId is invalid (<= 0)', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(home: EventDetailsScreen(eventId: -1)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Invalid or missing event ID.'), findsOneWidget);
      expect(find.text('Go Back'), findsOneWidget);
    });

    testWidgets(
      'renders event details, body, distance, metrics, and participants in mock mode',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(home: EventDetailsScreen(eventId: 101)),
        );
        await tester.pumpAndSettle();

        // Title & header
        expect(find.text('Sunset Lake Trail Run'), findsOneWidget);
        expect(find.text('Event Details'), findsOneWidget);

        // Body (description)
        expect(
          find.text(
            'Join students for a relaxed 5km evening jog along Lake Geneva starting from Centre Sportif Dorigny.',
          ),
          findsOneWidget,
        );

        // Distance (5000m -> 5.0 km)
        expect(find.text('5.0'), findsOneWidget);
        expect(find.text('km'), findsOneWidget);

        // Participants section & list
        expect(find.textContaining('Participants'), findsWidgets);
        expect(find.text('Robin.Doe'), findsOneWidget);
        expect(find.text('Camille.B'), findsOneWidget);

        // Initial join state: Robin.Doe is already enrolled in 101
        expect(find.text('Leave Event'), findsOneWidget);
      },
    );

    testWidgets('initial join state is not enrolled for event 102', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(home: EventDetailsScreen(eventId: 102)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Morning Campus Interval Training'), findsOneWidget);
      expect(find.text('Join Event'), findsOneWidget);
    });

    testWidgets(
      'toggles join and leave event with state and participant count updates',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(home: EventDetailsScreen(eventId: 102)),
        );
        await tester.pumpAndSettle();

        // Initially not joined
        expect(find.text('Join Event'), findsOneWidget);
        final initialCountText = find.text('6');
        expect(initialCountText, findsOneWidget);

        // Tap Join Event
        await tester.tap(find.text('Join Event'));
        await tester.pumpAndSettle();

        // Now joined: button changes to Leave Event, count becomes 7
        expect(find.text('Leave Event'), findsOneWidget);
        expect(find.text('7'), findsOneWidget);
        expect(find.text('Successfully joined the event!'), findsOneWidget);
        expect(find.text('Robin.Doe'), findsOneWidget);

        // Tap Leave Event
        await tester.tap(find.text('Leave Event'));
        await tester.pumpAndSettle();

        // Now left: button changes back to Join Event, count decrements to 6
        expect(find.text('Join Event'), findsOneWidget);
        expect(find.text('6'), findsOneWidget);
        expect(find.text('You have left the event.'), findsOneWidget);
      },
    );

    testWidgets('route AppRoutes.eventDetails opens screen with int argument', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          onGenerateRoute: AppRoutes.generateRoute,
          initialRoute: '/',
          routes: {
            '/': (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () => Navigator.pushNamed(
                  context,
                  AppRoutes.eventDetails,
                  arguments: 101,
                ),
                child: const Text('Open Event'),
              ),
            ),
          },
        ),
      );

      await tester.tap(find.text('Open Event'));
      await tester.pumpAndSettle();

      expect(find.text('Sunset Lake Trail Run'), findsOneWidget);
      expect(find.text('Event Details'), findsOneWidget);
    });

    testWidgets(
      'route AppRoutes.eventDetails with missing argument shows error state instead of crashing',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            onGenerateRoute: AppRoutes.generateRoute,
            initialRoute: '/',
            routes: {
              '/': (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () => Navigator.pushNamed(
                    context,
                    AppRoutes.eventDetails,
                    arguments: null,
                  ),
                  child: const Text('Open Broken Event'),
                ),
              ),
            },
          ),
        );

        await tester.tap(find.text('Open Broken Event'));
        await tester.pumpAndSettle();

        expect(find.text('Invalid or missing event ID.'), findsOneWidget);
        expect(find.text('Go Back'), findsOneWidget);
      },
    );
  });

  group('EventDetailsScreen.formatShareText', () {
    Event buildEvent({
      String title = '  Sunset Lake Trail Run  ',
      String body = 'Relaxed 5km evening jog along the lake.',
      DateTime? startTime,
      DateTime? endTime,
      String? location,
    }) {
      return Event(
        id: 101,
        title: title,
        body: body,
        startTime: startTime ?? DateTime(2026, 6, 15, 18, 0),
        endTime: endTime ?? DateTime(2026, 6, 15, 19, 30),
        participantCount: 9,
        createdAt: DateTime(2026, 6, 1),
        location: location,
      );
    }

    test('includes title, formatted date/time, location and description', () {
      final text = EventDetailsScreen.formatShareText(
        buildEvent(location: '  Centre Sportif Dorigny  '),
      );

      expect(
        text,
        'Sunset Lake Trail Run\n'
        'When: Monday, Jun 15, 2026 • 18:00 – 19:30\n'
        'Where: Centre Sportif Dorigny\n'
        '\n'
        'Relaxed 5km evening jog along the lake.',
      );
    });

    test('omits location when location is null', () {
      final text = EventDetailsScreen.formatShareText(
        buildEvent(location: null),
      );

      expect(text, isNot(contains('Where:')));
      expect(
        text,
        'Sunset Lake Trail Run\n'
        'When: Monday, Jun 15, 2026 • 18:00 – 19:30\n'
        '\n'
        'Relaxed 5km evening jog along the lake.',
      );
    });

    test('omits location when location is whitespace-only', () {
      final text = EventDetailsScreen.formatShareText(
        buildEvent(location: '   '),
      );

      expect(text, isNot(contains('Where:')));
    });

    test(
      'omits blank line and description when body is empty or whitespace',
      () {
        final emptyBodyText = EventDetailsScreen.formatShareText(
          buildEvent(body: '', location: 'EPFL Esplanade'),
        );
        final blankBodyText = EventDetailsScreen.formatShareText(
          buildEvent(body: '   \n  ', location: null),
        );

        expect(
          emptyBodyText,
          'Sunset Lake Trail Run\n'
          'When: Monday, Jun 15, 2026 • 18:00 – 19:30\n'
          'Where: EPFL Esplanade',
        );
        expect(
          blankBodyText,
          'Sunset Lake Trail Run\n'
          'When: Monday, Jun 15, 2026 • 18:00 – 19:30',
        );
      },
    );

    test('formats multi-day event date/time cleanly across days', () {
      final text = EventDetailsScreen.formatShareText(
        buildEvent(
          startTime: DateTime(2026, 6, 15, 18, 0),
          endTime: DateTime(2026, 6, 16, 10, 0),
          body: '',
        ),
      );

      expect(
        text,
        'Sunset Lake Trail Run\n'
        'When: Monday, Jun 15, 2026 18:00 – Jun 16, 10:00',
      );
    });
  });

  group('EventDetailsScreen share action', () {
    testWidgets('hides share button when eventId is invalid', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: EventDetailsScreen(eventId: null)),
      );
      await tester.pumpAndSettle();

      expect(find.byTooltip('Share event'), findsNothing);

      await tester.pumpWidget(
        const MaterialApp(home: EventDetailsScreen(eventId: -1)),
      );
      await tester.pumpAndSettle();

      expect(find.byTooltip('Share event'), findsNothing);
    });

    testWidgets('hides share button while loading', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: EventDetailsScreen(eventId: 101)),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byTooltip('Share event'), findsNothing);

      await tester.pumpAndSettle();
      expect(find.byTooltip('Share event'), findsOneWidget);
    });

    testWidgets('hides share button in error state', (tester) async {
      MockDataService().requestOverride = (method, path) =>
          method == 'GET' && path == '/events/101'
          ? http.Response('{"message":"Server error"}', 500)
          : null;

      await tester.pumpWidget(
        const MaterialApp(home: EventDetailsScreen(eventId: 101)),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
      expect(find.byTooltip('Share event'), findsNothing);
    });

    testWidgets('invokes share callback without Where line when no location', (
      tester,
    ) async {
      final sharedCalls = <ShareParams>[];

      await tester.pumpWidget(
        MaterialApp(
          home: EventDetailsScreen(
            eventId: 101,
            shareData: (params) async => sharedCalls.add(params),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final shareButton = find.byTooltip('Share event');
      expect(shareButton, findsOneWidget);
      final iconButton = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, Icons.ios_share),
      );
      expect(iconButton.color, AppColors.primary);
      expect(iconButton.tooltip, 'Share event');
      expect(
        find.descendant(
          of: shareButton,
          matching: find.byIcon(Icons.ios_share),
        ),
        findsOneWidget,
      );

      await tester.tap(shareButton);
      await tester.pumpAndSettle();

      expect(sharedCalls, hasLength(1));
      final text = sharedCalls.single.text ?? '';
      expect(text, contains('Sunset Lake Trail Run'));
      expect(text, contains('When: '));
      expect(text, isNot(contains('Where:')));
      expect(
        text,
        contains(
          'Join students for a relaxed 5km evening jog along Lake Geneva starting from Centre Sportif Dorigny.',
        ),
      );
    });

    testWidgets('invokes share callback with location when present', (
      tester,
    ) async {
      final sharedCalls = <ShareParams>[];
      MockDataService().requestOverride = (method, path) {
        if (method == 'GET' && path == '/events/101') {
          return http.Response(
            json.encode({
              'id': 101,
              'title': 'Sunset Lake Trail Run',
              'body':
                  'Join students for a relaxed 5km evening jog along Lake Geneva starting from Centre Sportif Dorigny.',
              'start_time': '2026-06-15T16:00:00Z',
              'end_time': '2026-06-15T17:00:00Z',
              'distance_m': 5000.0,
              'participant_count': 9,
              'location': 'Centre Sportif Dorigny',
              'created_at': '2026-06-01T10:00:00Z',
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return null;
      };

      await tester.pumpWidget(
        MaterialApp(
          home: EventDetailsScreen(
            eventId: 101,
            shareData: (params) async => sharedCalls.add(params),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Share event'));
      await tester.pumpAndSettle();

      expect(sharedCalls, hasLength(1));
      final text = sharedCalls.single.text ?? '';
      expect(text, contains('Sunset Lake Trail Run'));
      expect(text, contains('When: '));
      expect(text, contains('Where: Centre Sportif Dorigny'));
      expect(
        text,
        contains(
          'Join students for a relaxed 5km evening jog along Lake Geneva starting from Centre Sportif Dorigny.',
        ),
      );
    });

    testWidgets('shows friendly SnackBar when sharing fails', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: EventDetailsScreen(
            eventId: 101,
            shareData: (_) async => throw Exception('Share sheet failed'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Share event'));
      await tester.pumpAndSettle();

      expect(
        find.text('Could not share the event. Please try again.'),
        findsOneWidget,
      );
      expect(find.textContaining('Share sheet failed'), findsNothing);
    });
  });
}
