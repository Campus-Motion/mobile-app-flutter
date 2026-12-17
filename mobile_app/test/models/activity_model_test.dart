import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_app/models/activity.dart';
import 'package:mobile_app/services/activity_service.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';
import 'package:mobile_app/widgets/activity_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Activity serialization', () {
    test('round-trips duration and distance_km via fromJson and toJson', () {
      final original = {
        'id': 42,
        'title': 'Lakeside Tempo Run',
        'type': 'run',
        'user_id': 1,
        'is_public': true,
        'duration': 42.5,
        'distance_km': 8.4,
        'body': 'Steady tempo along Dorigny.',
        'created_at': '2026-11-16T08:00:00Z',
      };

      final activity = Activity.fromJson(original);
      expect(activity.duration, 42.5);
      expect(activity.distanceKm, 8.4);

      final jsonMap = activity.toJson();
      expect(jsonMap['title'], 'Lakeside Tempo Run');
      expect(jsonMap['type'], 'run');
      expect(jsonMap['body'], 'Steady tempo along Dorigny.');
      expect(jsonMap['duration'], 42.5);
      expect(jsonMap['distance_km'], 8.4);
      expect(jsonMap['is_public'], isTrue);

      final reparsed = Activity.fromJson(jsonMap);
      expect(reparsed.duration, 42.5);
      expect(reparsed.distanceKm, 8.4);
    });

    test('falls back to distance_m / 1000 when distance_km is absent', () {
      final activity = Activity.fromJson({
        'id': 43,
        'title': 'Track Session',
        'type': 'run',
        'user_id': 1,
        'is_public': false,
        'duration': 20.0,
        'distance_m': 5000,
        'created_at': '2026-11-16T08:00:00Z',
      });

      expect(activity.distanceKm, 5.0);
    });

    test(
      'parses legacy payloads without distance_km and omits null fields in toJson',
      () {
        final activity = Activity.fromJson({
          'id': 44,
          'title': 'Legacy Walk',
          'type': 'walk',
          'user_id': 1,
          'is_public': false,
          'created_at': '2026-11-16T08:00:00Z',
        });

        expect(activity.duration, isNull);
        expect(activity.distanceKm, isNull);
        expect(activity.startedAt, isNull);
        expect(activity.elevationGainM, isNull);
        expect(activity.elevationLossM, isNull);
        expect(activity.waypointCount, isNull);
        expect(activity.source, isNull);
        expect(activity.effectiveDate, activity.createdAt);

        final jsonMap = activity.toJson();
        expect(jsonMap.containsKey('duration'), isFalse);
        expect(jsonMap.containsKey('distance_km'), isFalse);
        expect(jsonMap.containsKey('started_at'), isFalse);
        expect(jsonMap.containsKey('source'), isFalse);
        expect(jsonMap['is_public'], isFalse);
      },
    );

    test(
      'parses started_at and summary metrics and prefers startedAt in effectiveDate',
      () {
        final activity = Activity.fromJson({
          'id': 55,
          'title': 'Past FIT Hike',
          'type': 'hike',
          'user_id': 1,
          'is_public': false,
          'created_at': '2026-12-06T10:00:00Z',
          'started_at': '2026-10-15T07:30:00Z',
          'duration': 95.0,
          'distance_km': 11.4,
          'elevation_gain_m': 480,
          'elevation_loss_m': 475,
          'waypoint_count': 1240,
          'source': 'fit_import',
        });

        expect(activity.startedAt?.toUtc(), DateTime.utc(2026, 10, 15, 7, 30));
        expect(activity.effectiveDate, activity.startedAt);
        expect(activity.elevationGainM, 480);
        expect(activity.elevationLossM, 475);
        expect(activity.waypointCount, 1240);
        expect(activity.source, 'fit_import');
      },
    );
    test(
      'isTypeLocked, isDurationLocked, and isDistanceLocked reflect FIT status',
      () {
        final manual = Activity(
          id: 1,
          title: 'Manual Run',
          type: 'run',
          userId: 1,
          isPublic: false,
          createdAt: DateTime.now(),
          duration: 30,
          distanceKm: 5,
          hasFit: false,
        );
        expect(manual.isTypeLocked, isFalse);
        expect(manual.isDurationLocked, isFalse);
        expect(manual.isDistanceLocked, isFalse);

        final withFit = Activity(
          id: 2,
          title: 'Fit Run',
          type: 'run',
          userId: 1,
          isPublic: false,
          createdAt: DateTime.now(),
          duration: 35,
          distanceKm: 6.2,
          hasFit: true,
        );
        expect(withFit.isTypeLocked, isTrue);
        expect(withFit.isDurationLocked, isTrue);
        expect(withFit.isDistanceLocked, isTrue);

        final fitOtherNoStats = Activity(
          id: 3,
          title: 'Fit Other',
          type: 'other',
          userId: 1,
          isPublic: false,
          createdAt: DateTime.now(),
          hasFit: true,
        );
        expect(fitOtherNoStats.isTypeLocked, isFalse);
        expect(fitOtherNoStats.isDurationLocked, isFalse);
        expect(fitOtherNoStats.isDistanceLocked, isFalse);
      },
    );
  });

  group('ActivityCard formatting helpers', () {
    test('prefers explicit distanceKm over pace estimate', () {
      final activity = Activity(
        id: 1,
        title: 'Custom Distance Run',
        type: 'run',
        userId: 1,
        isPublic: false,
        duration: 30.0,
        distanceKm: 6.4,
        createdAt: DateTime(2026, 11, 16),
      );

      expect(ActivityCard.isDistanceEstimated(activity), isFalse);
      expect(ActivityCard.getActivityDistanceKm(activity), 6.4);
      expect(ActivityCard.getActivityDistanceString(activity), '6.4 km');
      expect(ActivityCard.getActivityDurationString(activity.duration), '30m');
    });

    test('marks pace-estimated distance with ~ when distanceKm is null', () {
      final cycle = Activity(
        id: 2,
        title: 'Afternoon Cycle',
        type: 'cycle',
        userId: 1,
        isPublic: false,
        duration: 90.0,
        createdAt: DateTime(2026, 11, 16),
      );

      expect(ActivityCard.isDistanceEstimated(cycle), isTrue);
      expect(ActivityCard.getActivityDistanceKm(cycle), 30.0);
      expect(ActivityCard.getActivityDistanceString(cycle), '~30.0 km');
      expect(ActivityCard.getActivityDurationString(cycle.duration), '1h 30m');
    });

    test('returns placeholder when both distanceKm and duration are null', () {
      final empty = Activity(
        id: 3,
        title: 'Unrecorded Session',
        type: 'other',
        userId: 1,
        isPublic: false,
        createdAt: DateTime(2026, 11, 16),
      );

      expect(ActivityCard.isDistanceEstimated(empty), isFalse);
      expect(ActivityCard.getActivityDistanceKm(empty), isNull);
      expect(ActivityCard.getActivityDistanceString(empty), '--');
      expect(ActivityCard.getActivityDurationString(empty.duration), '--');
    });
  });

  group('MockDataService and ActivityService persistence', () {
    setUp(() {
      ApiService.mockMode = true;
    });

    tearDown(() {
      ApiService.mockMode = false;
    });

    test('POST /activities persists duration and distance_km', () async {
      final mock = MockDataService();
      final response = mock.handlePost('/activities', {
        'title': 'Measured Trail Run',
        'type': 'run',
        'duration': 38.5,
        'distance_km': 7.1,
        'is_public': false,
      });

      expect(response.statusCode, 201);
      final body = json.decode(response.body) as Map<String, dynamic>;
      expect(body['duration'], 38.5);
      expect(body['distance_km'], 7.1);

      final activities = await ActivityService().getActivities();
      final created = activities.firstWhere((a) => a.id == body['id']);
      expect(created.duration, 38.5);
      expect(created.distanceKm, 7.1);

      final exported = created.toJson();
      expect(exported['duration'], 38.5);
      expect(exported['distance_km'], 7.1);
    });

    test(
      'ActivityService.createActivity round-trips duration and distanceKm',
      () async {
        final created = await ActivityService().createActivity(
          Activity(
            id: 0,
            title: 'Campus Loop',
            type: 'run',
            userId: 1,
            isPublic: false,
            duration: 27.0,
            distanceKm: 4.8,
            createdAt: DateTime.now(),
          ),
        );

        expect(created.duration, 27.0);
        expect(created.distanceKm, 4.8);
        expect(created.isPublic, isFalse);

        final allActivities = await ActivityService().getActivities(limit: 100);
        expect(allActivities, isNotEmpty);
        for (final activity in allActivities) {
          final exported = activity.toJson();
          expect(exported['duration'], isNotNull);
          expect(exported['distance_km'], isNotNull);
        }
      },
    );

    test(
      'POST /activities falls back to distance_m when distance_km omitted',
      () {
        final mock = MockDataService();
        final response = mock.handlePost('/activities', {
          'title': 'Track 5k',
          'type': 'run',
          'duration': 22.0,
          'distance_m': 5000,
        });

        expect(response.statusCode, 201);
        final body = json.decode(response.body) as Map<String, dynamic>;
        expect(body['distance_km'], 5.0);
      },
    );

    test(
      'getMyActivitiesPage isolates owned rows and iterates stable keyset pages even when a new activity is inserted',
      () async {
        final mock = MockDataService();
        addTearDown(() {
          mock.requestOverride = null;
          mock.resetMockActivities();
        });

        final baseTime = DateTime.utc(2026, 11, 1, 8, 0);
        final seeded = <Map<String, dynamic>>[
          for (int i = 1; i <= 25; i++)
            {
              'id': i,
              'title': 'My Run #$i',
              'type': i.isEven ? 'run' : 'cycle',
              'user_id': 1,
              'is_public': i % 3 == 0,
              'duration': 30.0,
              'distance_km': 5.0,
              'created_at': baseTime.add(Duration(hours: i)).toIso8601String(),
              'started_at': baseTime.add(Duration(hours: i)).toIso8601String(),
            },
          {
            'id': 999,
            'title': 'Other Member Public Run',
            'type': 'run',
            'user_id': 2,
            'is_public': true,
            'duration': 40.0,
            'distance_km': 8.0,
            'created_at': baseTime
                .add(const Duration(days: 5))
                .toIso8601String(),
            'started_at': baseTime
                .add(const Duration(days: 5))
                .toIso8601String(),
          },
        ];
        mock.seedMockActivities(seeded);

        final page1 = await ActivityService().getMyActivitiesPage(limit: 10);
        expect(page1.items.length, 10);
        expect(page1.hasMore, isTrue);
        expect(page1.nextCursor, isNotNull);
        expect(page1.items.every((a) => a.userId == 1), isTrue);
        expect(page1.items.first.id, 25);
        expect(page1.items.last.id, 16);

        // Insert a newer activity between page 1 and page 2: cursor must stay stable.
        await ActivityService().createActivity(
          Activity(
            id: 0,
            title: 'Inserted Mid-Pagination Run',
            type: 'run',
            userId: 1,
            isPublic: false,
            createdAt: DateTime.now(),
            duration: 20.0,
            distanceKm: 3.5,
          ),
        );

        final page2 = await ActivityService().getMyActivitiesPage(
          limit: 10,
          cursor: page1.nextCursor,
        );
        expect(page2.items.length, 10);
        expect(page2.hasMore, isTrue);
        expect(page2.items.first.id, 15);
        expect(page2.items.last.id, 6);

        final page3 = await ActivityService().getMyActivitiesPage(
          limit: 10,
          cursor: page2.nextCursor,
        );
        expect(page3.items.length, 5);
        expect(page3.hasMore, isFalse);
        expect(page3.nextCursor, isNull);
        expect(page3.items.first.id, 5);
        expect(page3.items.last.id, 1);

        final visitedIds = [
          ...page1.items.map((a) => a.id),
          ...page2.items.map((a) => a.id),
          ...page3.items.map((a) => a.id),
        ];
        expect(visitedIds.toSet().length, 25);
        expect(visitedIds, isNot(contains(999)));

        // Filters combine cleanly and reject invalid cursor/params with HTTP 400.
        final filtered = await ActivityService().getMyActivitiesPage(
          limit: 50,
          type: 'run',
          isPublic: true,
          after: baseTime.add(const Duration(hours: 6)),
          before: baseTime.add(const Duration(hours: 18)),
        );
        expect(filtered.items.map((a) => a.id).toList(), [18, 12, 6]);
        expect(
          mock.handleGet('/users/me/activities?cursor=not-valid').statusCode,
          400,
        );
        expect(
          mock.handleGet('/users/me/activities?public=maybe').statusCode,
          400,
        );
      },
    );

    test(
      'getMyActivitiesPage falls back to GET /activities without truncating owned rows on 404 and throws on cursor 404',
      () async {
        final mock = MockDataService();
        addTearDown(() async {
          mock.requestOverride = null;
          mock.resetMockActivities();
          await AuthService().logout();
        });

        await AuthService().login('robin.doe@epfl.ch', 'password123');
        final baseTime = DateTime.utc(2026, 11, 1, 8, 0);
        final legacyRows = <Map<String, dynamic>>[
          for (int i = 1; i <= 25; i++)
            {
              'id': i,
              'title': 'Robin Owned Run #$i',
              'type': 'run',
              'user_id': 1,
              'is_public': false,
              'duration': 30.0,
              'distance_km': 5.0,
              'created_at': baseTime.add(Duration(hours: i)).toIso8601String(),
            },
          {
            'id': 999,
            'title': 'Camille Public Run',
            'type': 'run',
            'user_id': 2,
            'is_public': true,
            'duration': 25.0,
            'distance_km': 4.5,
            'created_at': baseTime
                .add(const Duration(days: 5))
                .toIso8601String(),
          },
        ];

        // Simulate a backend without GET /users/me/activities (HTTP 404) where
        // legacy GET /activities returns mixed public + own rows.
        mock.requestOverride = (method, path) {
          if (method == 'GET' && path.startsWith('/users/me/activities')) {
            return http.Response(
              json.encode({'message': 'Cannot GET /users/me/activities'}),
              404,
              headers: {'content-type': 'application/json'},
            );
          }
          if (method == 'GET' && path.startsWith('/activities')) {
            return http.Response(
              json.encode({'data': legacyRows}),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return null;
        };

        final page = await ActivityService().getMyActivitiesPage(limit: 20);
        expect(page.hasMore, isFalse);
        expect(page.nextCursor, isNull);
        expect(page.items.length, 25);
        expect(page.limit, 25);
        expect(page.items.every((a) => a.userId == 1), isTrue);

        // Cursor continuation returning 404 must surface an error rather than
        // pretending the history reached its end.
        await expectLater(
          ActivityService().getMyActivitiesPage(
            limit: 20,
            cursor: 'stale-cursor',
          ),
          throwsException,
        );
      },
    );

    test(
      'deleting a mock activity with waypoints and creating a manual activity does not reuse its ID or inherit its route',
      () async {
        final mock = MockDataService();
        addTearDown(mock.resetMockActivities);
        mock.resetMockActivities();

        expect(await ActivityService().getWaypoints(208), isNotEmpty);
        await ActivityService().deleteActivity(208);

        final created = await ActivityService().createActivity(
          Activity(
            id: 0,
            title: 'Fresh Manual Run',
            type: 'run',
            userId: 1,
            isPublic: false,
            duration: 20.0,
            distanceKm: 3.0,
            createdAt: DateTime.now(),
          ),
        );

        expect(created.id, greaterThan(208));
        expect(await ActivityService().getWaypoints(created.id), isEmpty);
        // Routes of existing activities remain intact.
        expect(await ActivityService().getWaypoints(201), isNotEmpty);
      },
    );
  });
}
