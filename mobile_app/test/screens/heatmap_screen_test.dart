import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/waypoint.dart';
import 'package:mobile_app/screens/app/heatmap/index.dart';
import 'package:mobile_app/services/activity_service.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';
import 'package:mobile_app/widgets/discipline_stats_card.dart';
import 'package:mobile_app/widgets/empty_state.dart';
import 'package:mobile_app/widgets/error_state.dart';
import 'package:mobile_app/widgets/route_map.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final sampleWaypoints = [
    Waypoint(
      id: 1,
      sequenceOrder: 0,
      latitude: 46.5200,
      longitude: 6.5650,
      altitudeM: 390.0,
      recordedAt: DateTime.utc(2026, 11, 10, 8, 0),
    ),
    Waypoint(
      id: 2,
      sequenceOrder: 1,
      latitude: 46.5220,
      longitude: 6.5680,
      altitudeM: 405.0,
      recordedAt: DateTime.utc(2026, 11, 10, 8, 5),
    ),
  ];

  group('HeatmapScreen widget tests', () {
    testWidgets(
      'renders My Heatmaps & Statistics title, discipline chips, stats, and map',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: HeatmapScreen(loadTracks: (_) async => [sampleWaypoints]),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('My Heatmaps & Statistics'), findsOneWidget);
        expect(find.text('Run'), findsOneWidget);
        expect(find.text('Cycle'), findsOneWidget);
        expect(find.text('Walk'), findsOneWidget);
        expect(find.text('Hike'), findsOneWidget);
        expect(find.text('Swim'), findsOneWidget);
        expect(find.text('Other'), findsOneWidget);
        expect(find.byType(DisciplineStatsCard), findsOneWidget);
        expect(find.text('Total elevation'), findsOneWidget);
        expect(find.text('+15 / -0'), findsOneWidget);
        expect(find.text('Heatmap'), findsOneWidget);
        expect(find.text('Map & Routes'), findsNothing);
        expect(find.byType(RouteMap), findsOneWidget);
      },
    );

    testWidgets('shows EmptyState when discipline has no GPS tracks', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(home: HeatmapScreen(loadTracks: (_) async => [])),
      );
      await tester.pumpAndSettle();

      expect(find.byType(DisciplineStatsCard), findsOneWidget);
      expect(find.byType(EmptyState), findsOneWidget);
      expect(
        find.text('No GPS activities recorded for this discipline.'),
        findsOneWidget,
      );
    });

    testWidgets('hides Total elevation when Swimming discipline is selected', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: HeatmapScreen(
            loadSummary: (discipline) async => DisciplineSummary(
              activityCount: 3,
              totalDistanceKm: 4.2,
              totalDurationMinutes: 90.0,
              elevationGainLoss: discipline == 'swim' ? null : (50, 50),
              tracks: const [],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Total elevation'), findsOneWidget);

      await tester.ensureVisible(find.text('Swim'));
      await tester.tap(find.text('Swim'));
      await tester.pumpAndSettle();

      expect(find.text('Activities'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('Total distance'), findsOneWidget);
      expect(find.text('4.2'), findsOneWidget);
      expect(find.text('Total time'), findsOneWidget);
      expect(find.text('1h 30'), findsOneWidget);
      expect(find.text('min'), findsOneWidget);
      expect(find.text('Total elevation'), findsNothing);
      expect(find.text('Best elevation'), findsNothing);
    });

    testWidgets(
      'shows only activity count for Other discipline and excludes heatmap',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: HeatmapScreen(
              loadSummary: (discipline) async => DisciplineSummary(
                activityCount: discipline == 'other' ? 6 : 1,
                totalDistanceKm: 10.0,
                totalDurationMinutes: 45.0,
                elevationGainLoss: (50, 50),
                tracks: discipline == 'other' ? const [] : [sampleWaypoints],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Other'));
        await tester.tap(find.text('Other'));
        await tester.pumpAndSettle();

        expect(find.text('Activities'), findsOneWidget);
        expect(find.text('6'), findsOneWidget);
        expect(find.text('Total distance'), findsNothing);
        expect(find.text('Total time'), findsNothing);
        expect(find.text('Total elevation'), findsNothing);
        expect(find.text('Heatmap'), findsOneWidget);
        expect(find.text('No heatmap for Other'), findsOneWidget);
      },
    );

    testWidgets(
      'displays higher activityCount than analyzed workouts when .fit files are missing',
      (tester) async {
        tester.view.physicalSize = const Size(320, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          MaterialApp(
            home: HeatmapScreen(
              loadSummary: (_) async => DisciplineSummary(
                activityCount: 4,
                totalDistanceKm: 22.5,
                totalDurationMinutes: 125.0,
                elevationGainLoss: (15, 0),
                tracks: [sampleWaypoints],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('4'), findsOneWidget);
        expect(find.text('22.5'), findsOneWidget);
        expect(find.text('2h 05'), findsOneWidget);
        expect(find.text('min'), findsOneWidget);
        expect(
          find.text('1 of 4 activities include GPS (.fit) data.'),
          findsOneWidget,
        );
        expect(find.text('Analyzed workouts'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('switching discipline chip triggers new tracks load', (
      tester,
    ) async {
      String loadedDiscipline = '';
      await tester.pumpWidget(
        MaterialApp(
          home: HeatmapScreen(
            loadTracks: (discipline) async {
              loadedDiscipline = discipline;
              if (discipline == 'cycle') {
                return [sampleWaypoints];
              }
              return [];
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(loadedDiscipline, 'run');

      await tester.tap(find.text('Cycle'));
      await tester.pumpAndSettle();

      expect(loadedDiscipline, 'cycle');
      expect(find.byType(RouteMap), findsOneWidget);
    });

    testWidgets('shows ErrorState on failure and retries when tapped', (
      tester,
    ) async {
      int attempts = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: HeatmapScreen(
            loadTracks: (_) async {
              attempts++;
              if (attempts == 1) {
                throw Exception('Network error');
              }
              return [sampleWaypoints];
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(ErrorState), findsOneWidget);
      expect(find.text('Unable to load heatmap.'), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.byType(RouteMap), findsOneWidget);
      expect(attempts, 2);
    });

    testWidgets(
      'renders Total and Best subsections with longest distance, duration and biggest absolute elevation',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: HeatmapScreen(
              loadSummary: (_) async => const DisciplineSummary(
                activityCount: 3,
                totalDistanceKm: 28.0,
                totalDurationMinutes: 150.0,
                elevationGainLoss: (210, 200),
                tracks: [],
                longestDistanceKm: 14.2,
                longestDurationMinutes: 72.0,
                biggestAbsoluteElevationM: 250,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Total'), findsOneWidget);
        expect(find.text('Best'), findsOneWidget);
        expect(find.text('Longest distance'), findsOneWidget);
        expect(find.text('14.2'), findsOneWidget);
        expect(find.text('Longest duration'), findsOneWidget);
        expect(find.text('1h 12'), findsOneWidget);
        expect(find.text('min'), findsNWidgets(2));
        expect(find.text('Best elevation'), findsOneWidget);
        expect(find.text('250'), findsOneWidget);
      },
    );

    test(
      'DisciplineSummary.fromTracks computes per-discipline bests with D+ + |D-| and omits elevation for swimming',
      () {
        final outAndBackTrack = [
          Waypoint(
            id: 10,
            sequenceOrder: 0,
            latitude: 46.5200,
            longitude: 6.5650,
            altitudeM: 390.0,
            recordedAt: DateTime.utc(2026, 11, 11, 8, 0),
          ),
          Waypoint(
            id: 11,
            sequenceOrder: 1,
            latitude: 46.5250,
            longitude: 6.5700,
            altitudeM: 460.0, // +70 m ascent
            recordedAt: DateTime.utc(2026, 11, 11, 8, 12),
          ),
          Waypoint(
            id: 12,
            sequenceOrder: 2,
            latitude: 46.5300,
            longitude: 6.5750,
            altitudeM: 410.0, // -50 m descent => |D-| = 50, D+ + |D-| = 120
            recordedAt: DateTime.utc(2026, 11, 11, 8, 25),
          ),
        ];

        final runSummary = DisciplineSummary.fromTracks([
          sampleWaypoints,
          outAndBackTrack,
        ], sport: 'run');
        expect(runSummary.biggestAbsoluteElevationM, 120);
        expect(runSummary.longestDurationMinutes, 25.0);
        expect(
          runSummary.longestDistanceKm,
          closeTo(Waypoint.trackDistanceKm(outAndBackTrack), 1e-6),
        );

        final swimSummary = DisciplineSummary.fromTracks([
          sampleWaypoints,
          outAndBackTrack,
        ], sport: 'swim');
        expect(swimSummary.biggestAbsoluteElevationM, isNull);
        expect(swimSummary.elevationGainLoss, isNull);
        expect(swimSummary.longestDurationMinutes, 25.0);
      },
    );

    testWidgets(
      'ignores stale in-flight discipline responses when switching tabs quickly',
      (tester) async {
        final runCompleter = Completer<DisciplineSummary>();
        final cycleCompleter = Completer<DisciplineSummary>();

        await tester.pumpWidget(
          MaterialApp(
            home: HeatmapScreen(
              loadSummary: (discipline) {
                if (discipline == 'run') return runCompleter.future;
                return cycleCompleter.future;
              },
            ),
          ),
        );
        await tester.pump();

        // Quickly switch to Cycle before Run finishes.
        await tester.tap(find.text('Cycle'));
        await tester.pump();

        // Cycle resolves first.
        cycleCompleter.complete(
          const DisciplineSummary(
            activityCount: 7,
            gpsActivityCount: 7,
            totalDistanceKm: 98.5,
            totalDurationMinutes: 240.0,
            elevationGainLoss: (400, 390),
            tracks: [],
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('98.5'), findsOneWidget);

        // Stale Run response resolves late and must not overwrite Cycle.
        runCompleter.complete(
          const DisciplineSummary(
            activityCount: 2,
            gpsActivityCount: 2,
            totalDistanceKm: 12.3,
            totalDurationMinutes: 60.0,
            elevationGainLoss: (50, 50),
            tracks: [],
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('98.5'), findsOneWidget);
        expect(find.text('12.3'), findsNothing);
      },
    );

    testWidgets(
      'loads stats from GET /users/me/activities/stats in mock mode and skips waypoints on Other',
      (tester) async {
        ApiService.mockMode = true;
        final mock = MockDataService();
        mock.resetMockActivities();
        final requestedPaths = <String>[];
        mock.requestOverride = (method, path) {
          requestedPaths.add('$method $path');
          return null;
        };
        addTearDown(() {
          mock.requestOverride = null;
          mock.resetMockActivities();
          ApiService.mockMode = false;
        });

        await tester.pumpWidget(const MaterialApp(home: HeatmapScreen()));
        await tester.pumpAndSettle();

        expect(requestedPaths, contains('GET /users/me/activities/stats'));
        expect(find.byType(DisciplineStatsCard), findsOneWidget);
        expect(find.text('11.3'), findsOneWidget);

        // Switching to Other uses stats endpoint only and never fetches waypoints.
        requestedPaths.clear();
        await tester.ensureVisible(find.text('Other'));
        await tester.tap(find.text('Other'));
        await tester.pumpAndSettle();

        expect(requestedPaths, ['GET /users/me/activities/stats']);
        expect(find.text('No heatmap for Other'), findsOneWidget);
      },
    );
  });
}
