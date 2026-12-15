import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/waypoint.dart';
import 'package:mobile_app/services/activity_service.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';

void main() {
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    ApiService.mockMode = true;
    await ApiService().clearToken();
  });

  tearDown(() async {
    MockDataService().requestOverride = null;
    await ApiService().clearToken();
    ApiService.mockMode = false;
  });

  group('ActivityService waypoints tests', () {
    test('getWaypoints returns waypoints for activity with track', () async {
      final service = ActivityService();
      final waypoints = await service.getWaypoints(201);

      expect(waypoints, isNotEmpty);
      expect(waypoints.length, greaterThanOrEqualTo(5));
      expect(waypoints.first.latitude, closeTo(46.5190, 0.001));
      expect(waypoints.first.longitude, closeTo(6.5660, 0.001));
    });

    test(
      'getWaypoints returns empty list for activity without track',
      () async {
        final service = ActivityService();
        final waypoints = await service.getWaypoints(999);

        expect(waypoints, isEmpty);
      },
    );

    test(
      'addWaypoints keeps every point of a route longer than one batch',
      () async {
        final service = ActivityService();
        // An activity id with no mock waypoints yet.
        const activityId = 900165;
        final count = ActivityService.waypointBatchSize * 2 + 200;
        final points = [
          for (var i = 0; i < count; i++)
            <String, dynamic>{
              'latitude': 46.5 + i * 0.00001,
              'longitude': 6.566,
              'recorded_at': DateTime.utc(
                2026,
                12,
                3,
                12,
              ).add(Duration(seconds: i)).toIso8601String(),
              'sequence_order': i + 1,
            },
        ];

        var waypointPosts = 0;
        MockDataService().requestOverride = (method, path) {
          if (method == 'POST' && path.endsWith('/waypoints')) waypointPosts++;
          return null;
        };

        await service.addWaypoints(activityId, points);
        final saved = await service.getWaypoints(activityId);

        // 1200 points at 500 per batch: three requests.
        expect(waypointPosts, 3);
        expect(saved, hasLength(count));
        expect(saved.first.sequenceOrder, 1);
        expect(saved.last.sequenceOrder, count);
      },
    );

    test('addRecordedRoute uploads the route without local ids', () async {
      final service = ActivityService();
      const activityId = 900166;
      final route = [
        for (var i = 1; i <= 2; i++)
          Waypoint(
            id: 7,
            sequenceOrder: i,
            recordedAt: DateTime.utc(2026, 12, 3, 12, 0, i),
            latitude: 46.519 + i * 0.001,
            longitude: 6.566,
            altitudeM: 400,
          ),
      ];

      await service.addRecordedRoute(activityId, route);
      final saved = await service.getWaypoints(activityId);

      expect(saved.map((w) => w.sequenceOrder), [1, 2]);
      expect(saved.map((w) => w.id), [0, 0]);
      expect(saved.first.altitudeM, 400);
    });
  });
}
