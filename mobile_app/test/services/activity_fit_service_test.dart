import 'dart:convert';
import 'dart:typed_data';
import 'package:file_selector/file_selector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile_app/models/activity.dart';
import 'package:mobile_app/models/waypoint.dart';
import 'package:mobile_app/services/activity_service.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => ApiService.mockMode = false);
  tearDown(() async {
    ApiService.mockMode = false;
    await ApiService().clearToken();
  });

  group('ActivityService FIT import & discipline tracks', () {
    test('importFit throws exception if bytes are empty', () async {
      await expectLater(
        ActivityService().importFit([]),
        throwsA(isA<Exception>()),
      );
    });

    test(
      'importFit sends multipart request and parses created activity',
      () async {
        await ApiService().setToken('test-token-123');
        final result = await http.runWithClient(
          () => ActivityService().importFit([0x0E, 0x10, 0x47]),
          () => MockClient((request) async {
            expect(request.url.path, '/activities/import-fit');
            expect(request.headers['Authorization'], 'Bearer test-token-123');
            expect(
              request.headers['content-type'],
              startsWith('multipart/form-data;'),
            );
            return http.Response(
              json.encode({
                'id': 301,
                'user_id': 1,
                'title': 'Imported FIT activity',
                'type': 'other',
                'duration': 40.0,
                'distance_km': 5.0,
                'is_public': false,
                'created_at': '2026-11-17T12:00:00Z',
              }),
              201,
            );
          }),
        );

        expect(result.id, 301);
        expect(result.title, 'Imported FIT activity');
        expect(result.type, 'other');
        expect(result.duration, 40.0);
      },
    );

    test('importFit works seamlessly in mockMode offline', () async {
      ApiService.mockMode = true;
      final beforeCount = (await ActivityService().getActivities()).length;

      final activity = await ActivityService().importFit([
        1,
        2,
        3,
        4,
        5,
      ], filename: 'my_run.fit');

      expect(activity.id, greaterThan(200));
      expect(activity.title, 'Imported FIT activity');
      expect(activity.type, 'other');

      // Check waypoints were populated in mock mode
      final waypoints = await ActivityService().getWaypoints(activity.id);
      expect(waypoints, isNotEmpty);

      final afterCount = (await ActivityService().getActivities()).length;
      expect(afterCount, beforeCount + 1);
    });

    test('getDisciplineTracks excludes "other" discipline', () async {
      ApiService.mockMode = true;
      final tracks = await ActivityService().getDisciplineTracks('other');
      expect(tracks, isEmpty);
    });

    test(
      'getDisciplineTracks returns 2 distinct tracks per discipline in mock mode',
      () async {
        ApiService.mockMode = true;
        MockDataService().resetMockActivities();
        for (final sport in ['run', 'cycle', 'walk', 'hike']) {
          final tracks = await ActivityService().getDisciplineTracks(sport);
          expect(tracks.length, 2, reason: 'Expected 2 tracks for $sport');
          for (final track in tracks) {
            expect(track.length, greaterThanOrEqualTo(2));
            expect(track.first, isA<Waypoint>());
          }
        }
        final runTracks = await ActivityService().getDisciplineTracks('run');
        final cycleTracks = await ActivityService().getDisciplineTracks(
          'cycle',
        );
        expect(
          runTracks.first.first.latitude,
          isNot(equals(cycleTracks.first.first.latitude)),
        );
      },
    );

    test('importFitFile rejects non-.fit files', () async {
      final badFile = XFile.fromData(
        Uint8List.fromList([1, 2, 3]),
        name: 'test.gpx',
        path: 'test.gpx',
      );
      await expectLater(
        ActivityService().importFitFile(badFile),
        throwsA(
          predicate(
            (e) =>
                e is Exception &&
                e.toString().contains('Please select a .fit file'),
          ),
        ),
      );
    });

    test('importFitFile imports valid XFile ending in .fit', () async {
      ApiService.mockMode = true;
      final file = XFile.fromData(
        Uint8List.fromList([1, 2, 3, 4]),
        name: 'track.FIT',
        path: 'track.FIT',
      );
      final activity = await ActivityService().importFitFile(file);
      expect(activity.id, greaterThan(200));
    });

    test(
      'importFitFolder filters only .fit files and creates one activity per .fit file',
      () async {
        ApiService.mockMode = true;
        MockDataService().resetMockActivities();
        final beforeCount = (await ActivityService().getActivities(
          limit: 200,
        )).length;

        final folderFiles = [
          XFile.fromData(
            Uint8List.fromList([1, 2, 3, 4]),
            name: 'course_1.fit',
            path: 'course_1.fit',
          ),
          XFile.fromData(
            Uint8List.fromList([5, 6, 7]),
            name: 'notes.txt',
            path: 'notes.txt',
          ),
          XFile.fromData(
            Uint8List.fromList([8, 9, 10, 11]),
            name: 'course_2.FIT',
            path: 'course_2.FIT',
          ),
          XFile.fromData(
            Uint8List.fromList([12, 13]),
            name: 'other_track.gpx',
            path: 'other_track.gpx',
          ),
        ];

        final result = await ActivityService().importFitFolder(
          folderFiles,
          fallbackType: 'run',
        );

        expect(result.importedCount, 2);
        expect(result.skippedNonFitCount, 2);
        expect(result.failedFitCount, 0);

        final afterCount = (await ActivityService().getActivities(
          limit: 200,
        )).length;
        expect(afterCount, beforeCount + 2);
      },
    );

    test(
      'getDisciplineSummary counts activities without .fit and omits elevation for swim',
      () async {
        ApiService.mockMode = true;
        MockDataService().resetMockActivities();

        // Add a manual run without a .fit GPS track
        await ActivityService().createActivity(
          Activity(
            id: 0,
            title: 'Treadmill Run',
            type: 'run',
            userId: 1,
            isPublic: false,
            createdAt: DateTime.now(),
            duration: 30.0,
            distanceKm: 5.0,
          ),
        );

        final runSummary = await ActivityService().getDisciplineSummary('run');
        // 2 initial GPS runs + 1 manual run without .fit
        expect(runSummary.activityCount, 3);
        expect(runSummary.tracks.length, 2);
        expect(runSummary.totalDistanceKm, closeTo(6.2 + 5.1 + 5.0, 0.01));
        expect(
          runSummary.totalDurationMinutes,
          closeTo(34.5 + 28.0 + 30.0, 0.01),
        );
        expect(runSummary.elevationGainLoss, isNotNull);

        // Add a swim activity: elevationGainLoss must be null even if queried
        await ActivityService().createActivity(
          Activity(
            id: 0,
            title: 'Pool Laps',
            type: 'swim',
            userId: 1,
            isPublic: false,
            createdAt: DateTime.now(),
            duration: 45.0,
            distanceKm: 1.5,
          ),
        );

        final swimSummary = await ActivityService().getDisciplineSummary(
          'swim',
        );
        expect(swimSummary.activityCount, 1);
        expect(swimSummary.tracks, isEmpty);
        expect(swimSummary.totalDistanceKm, closeTo(1.5, 0.01));
        expect(swimSummary.totalDurationMinutes, closeTo(45.0, 0.01));
        expect(swimSummary.elevationGainLoss, isNull);
      },
    );

    test(
      'getDisciplineStats calls GET /users/me/activities/stats without fetching waypoints, isolates owner, and validates filters',
      () async {
        ApiService.mockMode = true;
        final mock = MockDataService();
        addTearDown(() {
          mock.requestOverride = null;
          mock.resetMockActivities();
        });

        final baseTime = DateTime.utc(2026, 11, 1, 8, 0);
        mock.seedMockActivities([
          {
            'id': 301,
            'title': 'Owned Run A',
            'type': 'run',
            'user_id': 1,
            'is_public': false,
            'duration': 30.0,
            'distance_km': 6.0,
            'elevation_gain_m': 80,
            'elevation_loss_m': 70,
            'waypoint_count': 120,
            'created_at': baseTime.toIso8601String(),
            'started_at': baseTime.toIso8601String(),
          },
          {
            'id': 302,
            'title': 'Owned Run B',
            'type': 'run',
            'user_id': 1,
            'is_public': true,
            'duration': 50.0,
            'distance_km': 10.5,
            'elevation_gain_m': 120,
            'elevation_loss_m': 110,
            'waypoint_count': 0,
            'source': 'manual',
            'created_at': baseTime
                .add(const Duration(days: 5))
                .toIso8601String(),
            'started_at': baseTime
                .add(const Duration(days: 5))
                .toIso8601String(),
          },
          {
            'id': 303,
            'title': 'Other User Public Run',
            'type': 'run',
            'user_id': 2,
            'is_public': true,
            'duration': 90.0,
            'distance_km': 20.0,
            'elevation_gain_m': 500,
            'elevation_loss_m': 500,
            'waypoint_count': 300,
            'created_at': baseTime
                .add(const Duration(days: 2))
                .toIso8601String(),
            'started_at': baseTime
                .add(const Duration(days: 2))
                .toIso8601String(),
          },
        ]);

        final requestedPaths = <String>[];
        mock.requestOverride = (method, path) {
          requestedPaths.add('$method $path');
          return null;
        };

        final stats = await ActivityService().getDisciplineStats('run');
        expect(requestedPaths, ['GET /users/me/activities/stats']);
        expect(stats.activityCount, 2);
        expect(stats.analyzedCount, 1);
        expect(stats.totalDistanceKm, closeTo(16.5, 0.01));
        expect(stats.totalDurationMinutes, closeTo(80.0, 0.01));
        expect(stats.elevationGainLoss, (200, 180));
        expect(stats.longestDistanceKm, closeTo(10.5, 0.01));
        expect(stats.longestDurationMinutes, closeTo(50.0, 0.01));
        expect(stats.biggestAbsoluteElevationM, 230);

        // Date-range filtering and empty discipline return zeroed counts and null records.
        final ranged = await ActivityService().getDisciplineStats(
          'run',
          after: baseTime.add(const Duration(days: 3)),
        );
        expect(ranged.activityCount, 1);
        expect(ranged.totalDistanceKm, closeTo(10.5, 0.01));

        final empty = await ActivityService().getDisciplineStats('cycle');
        expect(empty.activityCount, 0);
        expect(empty.analyzedCount, 0);
        expect(empty.totalDistanceKm, 0.0);
        expect(empty.longestDistanceKm, isNull);
        expect(empty.longestDurationMinutes, isNull);
        expect(empty.biggestAbsoluteElevationM, isNull);

        // group_by=type and Cache-Control header + 400 validation.
        final groupedResp = mock.handleGet(
          '/users/me/activities/stats?group_by=type',
        );
        expect(groupedResp.statusCode, 200);
        expect(groupedResp.headers['cache-control'], 'no-store');
        final groupedBody =
            json.decode(groupedResp.body) as Map<String, dynamic>;
        expect((groupedBody['data'] as Map<String, dynamic>)['run'], isNotNull);

        expect(
          mock
              .handleGet('/users/me/activities/stats?group_by=invalid')
              .statusCode,
          400,
        );
        expect(
          mock
              .handleGet('/users/me/activities/stats?after=bad-date')
              .statusCode,
          400,
        );
      },
    );

    test(
      'getDisciplineSummary caps waypoint fetches at 20 while preserving full server counts and falls back cleanly on 404',
      () async {
        ApiService.mockMode = true;
        final mock = MockDataService();
        addTearDown(() async {
          mock.requestOverride = null;
          mock.resetMockActivities();
          await AuthService().logout();
        });

        await AuthService().login('robin.doe@epfl.ch', 'password123');
        final baseTime = DateTime.utc(2026, 10, 1, 8, 0);
        mock.seedMockActivities([
          for (int i = 1; i <= 30; i++)
            {
              'id': 400 + i,
              'title': 'GPS Run #$i',
              'type': 'run',
              'user_id': 1,
              'is_public': false,
              'duration': 30.0,
              'distance_km': 5.0,
              'has_fit': true,
              'waypoint_count': 100,
              'elevation_gain_m': 40,
              'elevation_loss_m': 40,
              'created_at': baseTime.add(Duration(days: i)).toIso8601String(),
              'started_at': baseTime.add(Duration(days: i)).toIso8601String(),
            },
        ]);

        int waypointCalls = 0;
        mock.requestOverride = (method, path) {
          if (method == 'GET' && path.endsWith('/waypoints')) {
            waypointCalls++;
          }
          return null;
        };

        final summary = await ActivityService().getDisciplineSummary('run');
        expect(summary.activityCount, 30);
        expect(summary.analyzedCount, 30);
        expect(summary.totalDistanceKm, closeTo(150.0, 0.01));
        expect(
          waypointCalls,
          lessThanOrEqualTo(ActivityService.maxHeatmapTrackActivities),
        );

        // Simulate unmerged Back_End_App#34 returning HTTP 404 on stats.
        waypointCalls = 0;
        mock.requestOverride = (method, path) {
          if (method == 'GET' && path == '/users/me/activities/stats') {
            return http.Response(
              json.encode({'message': 'Not Found'}),
              404,
              headers: {'content-type': 'application/json'},
            );
          }
          if (method == 'GET' && path.endsWith('/waypoints')) {
            waypointCalls++;
          }
          return null;
        };

        final fallbackSummary = await ActivityService().getDisciplineSummary(
          'run',
        );
        expect(fallbackSummary.activityCount, 30);
        expect(fallbackSummary.analyzedCount, 30);
        expect(fallbackSummary.totalDistanceKm, closeTo(150.0, 0.01));
        expect(fallbackSummary.elevationGainLoss, (1200, 1200));
        expect(
          waypointCalls,
          lessThanOrEqualTo(ActivityService.maxHeatmapTrackActivities),
        );
      },
    );

    test(
      'getDisciplineTracks includes manual activities with attached waypoints and follows cursors past non-GPS pages',
      () async {
        ApiService.mockMode = true;
        final mock = MockDataService();
        addTearDown(() {
          mock.requestOverride = null;
          mock.resetMockActivities();
        });

        // 1. Manual activity with waypoints attached via addWaypoints (unknown waypoint_count).
        mock.seedMockActivities([]);
        final created = await ActivityService().createActivity(
          Activity(
            id: 0,
            title: 'Manual With Attached Route',
            type: 'run',
            userId: 1,
            isPublic: false,
            duration: 20.0,
            distanceKm: 3.0,
            createdAt: DateTime.now(),
          ),
        );
        await ActivityService().addWaypoints(created.id, [
          {
            'sequence_order': 0,
            'latitude': 46.5200,
            'longitude': 6.5650,
            'altitude_m': 390.0,
            'recorded_at': '2026-11-10T08:00:00Z',
          },
          {
            'sequence_order': 1,
            'latitude': 46.5220,
            'longitude': 6.5680,
            'altitude_m': 405.0,
            'recorded_at': '2026-11-10T08:05:00Z',
          },
        ]);

        final attachedTracks = await ActivityService().getDisciplineTracks(
          'run',
        );
        expect(attachedTracks.length, 1);

        // 2. Latest 105 runs have waypoint_count = 0; oldest run on page 2 has GPS.
        final baseTime = DateTime.utc(2026, 6, 1, 8, 0);
        mock.seedMockActivities([
          {
            'id': 201,
            'title': 'Older GPS Run On Page 2',
            'type': 'run',
            'user_id': 1,
            'is_public': false,
            'duration': 35.0,
            'distance_km': 6.2,
            'has_fit': true,
            'waypoint_count': 7,
            'created_at': baseTime.toIso8601String(),
            'started_at': baseTime.toIso8601String(),
          },
          for (int i = 1; i <= 105; i++)
            {
              'id': 600 + i,
              'title': 'No-GPS Run #$i',
              'type': 'run',
              'user_id': 1,
              'is_public': false,
              'duration': 25.0,
              'distance_km': 5.0,
              'waypoint_count': 0,
              'source': 'manual',
              'created_at': baseTime.add(Duration(hours: i)).toIso8601String(),
              'started_at': baseTime.add(Duration(hours: i)).toIso8601String(),
            },
        ]);

        final pagedTracks = await ActivityService().getDisciplineTracks('run');
        expect(pagedTracks.length, 1);

        // 3. 404 fallback aggregates all 106 runs across cursor pages without truncating at 100.
        mock.requestOverride = (method, path) {
          if (method == 'GET' && path == '/users/me/activities/stats') {
            return http.Response(
              json.encode({'message': 'Not Found'}),
              404,
              headers: {'content-type': 'application/json'},
            );
          }
          return null;
        };

        final fallbackAllPages = await ActivityService().getDisciplineStats(
          'run',
        );
        expect(fallbackAllPages.activityCount, 106);
        expect(fallbackAllPages.analyzedCount, 1);
        expect(
          fallbackAllPages.totalDistanceKm,
          closeTo(6.2 + 105 * 5.0, 0.01),
        );
      },
    );

    test(
      'getDisciplineTracks prioritizes known GPS activities ahead of unknown-count manual rows',
      () async {
        ApiService.mockMode = true;
        final mock = MockDataService();
        addTearDown(() {
          mock.requestOverride = null;
          mock.resetMockActivities();
        });

        final baseTime = DateTime.utc(2026, 7, 1, 8, 0);
        // 25 newer manual rows without waypoint_count + 1 older known GPS run (id 201).
        mock.seedMockActivities([
          {
            'id': 201,
            'title': 'Known Older GPS Run',
            'type': 'run',
            'user_id': 1,
            'is_public': false,
            'duration': 35.0,
            'distance_km': 6.2,
            'has_fit': true,
            'created_at': baseTime.toIso8601String(),
            'started_at': baseTime.toIso8601String(),
          },
          for (int i = 1; i <= 25; i++)
            {
              'id': 700 + i,
              'title': 'Recent Manual Unknown Count #$i',
              'type': 'run',
              'user_id': 1,
              'is_public': false,
              'duration': 20.0,
              'distance_km': 4.0,
              'source': 'manual',
              'created_at': baseTime.add(Duration(hours: i)).toIso8601String(),
              'started_at': baseTime.add(Duration(hours: i)).toIso8601String(),
            },
        ]);

        final tracks = await ActivityService().getDisciplineTracks('run');
        expect(tracks.length, 1);
      },
    );
  });
}
