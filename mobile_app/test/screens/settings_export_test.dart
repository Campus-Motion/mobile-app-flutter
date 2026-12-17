import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_app/models/health.dart';
import 'package:mobile_app/screens/app/profile/settings.dart';
import 'package:mobile_app/services/activity_draft_service.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';
import 'package:share_plus/share_plus.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    ActivityDraftService().setStorageForTesting(const FlutterSecureStorage());
    await ActivityDraftService().clearAll();

    ApiService.mockMode = true;
    ApiService.onSessionExpired = null;
    await ApiService().clearToken();
    AuthService().clearCurrentUser();

    MockDataService().requestOverride = null;
    MockDataService().setMockUserProfile(userId: 1);
    MockDataService().resetMockHealth();
    MockDataService().resetMockActivities();
    MockDataService().resetMockFollows();
    MockDataService().resetMockOrganizations();
  });

  tearDown(() async {
    MockDataService().requestOverride = null;
    MockDataService().setMockUserProfile(userId: 1);
    MockDataService().resetMockHealth();
    MockDataService().resetMockActivities();
    MockDataService().resetMockFollows();
    MockDataService().resetMockOrganizations();

    await ActivityDraftService().clearAll();
    await ApiService().clearToken();
    AuthService().clearCurrentUser();
    ApiService.onSessionExpired = null;
    ApiService.mockMode = false;
  });

  Future<void> pumpSettings(
    WidgetTester tester, {
    required Future<void> Function(ShareParams params) shareData,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await AuthService().login('robin.doe@epfl.ch', 'password123');
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(0.6)),
          child: child!,
        ),
        home: ProfileSettingsScreen(shareData: shareData),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapExport(WidgetTester tester) async {
    final finder = find.text('Export My Data');
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<Map<String, dynamic>> decodeSharedJsonFile(ShareParams params) async {
    expect(params.files, hasLength(1));
    final file = params.files!.single;
    final bytes = await file.readAsBytes();
    return json.decode(utf8.decode(bytes)) as Map<String, dynamic>;
  }

  testWidgets(
    'full export shares a dated .json file with all user sections including followers and following',
    (tester) async {
      final sharedCalls = <ShareParams>[];
      await pumpSettings(tester, shareData: (p) async => sharedCalls.add(p));

      final requests = <String>[];
      MockDataService().requestOverride = (method, path) {
        requests.add('$method $path');
        return null;
      };

      await tapExport(tester);

      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(
        requests,
        containsAll([
          'GET /users/me',
          'GET /users/me/preferences',
          'GET /health',
          'GET /activities/export',
          'GET /users/1/followers',
          'GET /users/1/following',
          'GET /users/me/events',
          'GET /users/me/organizations',
          'GET /users/me/organization-proposals',
        ]),
      );

      expect(sharedCalls, hasLength(1));
      final params = sharedCalls.single;
      expect(params.subject, 'Campus Motion Data Export');
      expect(params.text, isNull);

      final expectedDate = HealthData.formatDate(DateTime.now().toUtc());
      final expectedName = 'campus-motion-export-$expectedDate.json';
      expect(params.files, hasLength(1));
      expect(params.files!.single.mimeType, 'application/json');
      expect(params.fileNameOverrides, [expectedName]);

      final decoded = await decodeSharedJsonFile(params);
      expect(decoded['app'], 'Campus Motion');
      expect(DateTime.tryParse(decoded['exported_at'] as String), isNotNull);

      final user = decoded['user'] as Map<String, dynamic>;
      expect(user['id'], 1);
      expect(user['username'], 'Robin.Doe');
      expect(user['email'], 'robin.doe@epfl.ch');

      final preferences = decoded['preferences'] as Map<String, dynamic>;
      expect(preferences['goal'], 'stay_active');
      expect(preferences['max_distance_km'], 15.0);

      final health = decoded['health_data'] as Map<String, dynamic>;
      expect(health['born'], '2002-04-12');
      expect(health['consent_given_at'], isNotNull);
      expect(health['retain_until'], isNotNull);
      // Decrypted on the device: the export holds the values, not ciphertext.
      expect(health['weight_kg'], 68.5);
      expect(health['height_cm'], 178.0);
      expect(health.containsKey('sensitive_data'), isFalse);

      final activities = decoded['activities'] as List<dynamic>;
      expect(activities, hasLength(8));

      final followers = (decoded['followers'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      expect(followers.map((u) => u['username']), ['Marc.V', 'Camille.B']);
      for (final follower in followers) {
        expect(follower.containsKey('email'), isFalse);
      }

      final following = (decoded['following'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      expect(following.map((u) => u['username']), ['Sarah.L']);
      for (final followed in following) {
        expect(followed.containsKey('email'), isFalse);
      }

      final joinedEvents = (decoded['joined_events'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      expect(joinedEvents.map((e) => e['id']), [104, 101]);
      expect(joinedEvents.map((e) => e['title']), [
        'Past Campus Welcome Run',
        'Sunset Lake Trail Run',
      ]);
      for (final event in joinedEvents) {
        expect(event['joined_at'], isNotNull);
      }

      expect(decoded.containsKey('workout_draft'), isTrue);
      expect(decoded['pending_activities'], isA<List<dynamic>>());
      expect(decoded['followed_organizations'], isA<List<dynamic>>());
      expect(decoded['organization_proposals'], isA<List<dynamic>>());
    },
  );

  testWidgets('exports health_data as null only when GET /health returns 404', (
    tester,
  ) async {
    final sharedCalls = <ShareParams>[];
    await pumpSettings(tester, shareData: (p) async => sharedCalls.add(p));

    MockDataService().requestOverride = (method, path) {
      if (method == 'GET' && path == '/health') {
        return http.Response('{"message":"No health data found"}', 404);
      }
      return null;
    };

    await tapExport(tester);

    expect(sharedCalls, hasLength(1));
    final decoded = await decodeSharedJsonFile(sharedCalls.single);
    expect(decoded.containsKey('health_data'), isTrue);
    expect(decoded['health_data'], isNull);
  });

  testWidgets(
    'stops export, names health data, and allows retry when GET /health fails',
    (tester) async {
      final sharedCalls = <ShareParams>[];
      await pumpSettings(tester, shareData: (p) async => sharedCalls.add(p));

      var failHealth = true;
      MockDataService().requestOverride = (method, path) {
        if (failHealth && method == 'GET' && path == '/health') {
          return http.Response('{"detail":"server error"}', 500);
        }
        return null;
      };

      await tapExport(tester);

      expect(sharedCalls, isEmpty);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(
        find.text(
          'Could not load health data for your data export. Please try again.',
        ),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsOneWidget);

      failHealth = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(sharedCalls, hasLength(1));
      final decoded = await decodeSharedJsonFile(sharedCalls.single);
      expect(decoded['health_data'], isA<Map<String, dynamic>>());
    },
  );

  testWidgets(
    'stops export and names preferences instead of exporting defaults when GET /users/me/preferences fails',
    (tester) async {
      final sharedCalls = <ShareParams>[];
      await pumpSettings(tester, shareData: (p) async => sharedCalls.add(p));

      MockDataService().requestOverride = (method, path) {
        if (method == 'GET' && path == '/users/me/preferences') {
          return http.Response('{"detail":"server error"}', 500);
        }
        return null;
      };

      await tapExport(tester);

      expect(sharedCalls, isEmpty);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(
        find.text(
          'Could not load preferences for your data export. Please try again.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('reports all failed sections when multiple endpoints fail', (
    tester,
  ) async {
    final sharedCalls = <ShareParams>[];
    await pumpSettings(tester, shareData: (p) async => sharedCalls.add(p));

    MockDataService().requestOverride = (method, path) {
      if (method == 'GET' &&
          (path == '/health' || path == '/users/1/followers')) {
        return http.Response('{"detail":"server error"}', 500);
      }
      return null;
    };

    await tapExport(tester);

    expect(sharedCalls, isEmpty);
    expect(
      find.text(
        'Could not load health data and followers for your data export. Please try again.',
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'falls back to plain text when the platform does not support sharing files',
    (tester) async {
      final sharedCalls = <ShareParams>[];
      await pumpSettings(
        tester,
        shareData: (params) async {
          sharedCalls.add(params);
          if (params.files != null) {
            throw UnimplementedError('Sharing files not supported on Linux');
          }
        },
      );

      await tapExport(tester);

      expect(sharedCalls, hasLength(2));
      expect(sharedCalls[0].files, hasLength(1));
      expect(sharedCalls[1].files, isNull);
      expect(sharedCalls[1].text, isNotNull);
      expect(sharedCalls[1].subject, 'Campus Motion Data Export');

      final decoded = json.decode(sharedCalls[1].text!) as Map<String, dynamic>;
      expect(decoded['app'], 'Campus Motion');
      expect(decoded['followers'], isA<List<dynamic>>());
      expect(decoded['following'], isA<List<dynamic>>());
      expect(decoded['joined_events'], isA<List<dynamic>>());
    },
  );

  testWidgets(
    'exports every page of followers and following when a user has more than 20',
    (tester) async {
      final seededFollowers = [
        for (var i = 0; i < 25; i++)
          {
            'id': 125 - i,
            'username': 'Follower.${125 - i}',
            'email': 'follower${125 - i}@epfl.ch',
            'role': 'student',
            'created_at': DateTime.utc(2026, 1, 1).toIso8601String(),
          },
      ];
      final seededFollowing = [
        for (var i = 0; i < 23; i++)
          {
            'id': 223 - i,
            'username': 'Following.${223 - i}',
            'email': 'following${223 - i}@unil.ch',
            'role': 'student',
            'created_at': DateTime.utc(2026, 1, 2).toIso8601String(),
          },
      ];
      MockDataService().seedMockFollowers(seededFollowers);
      MockDataService().seedMockFollowing(seededFollowing);

      final sharedCalls = <ShareParams>[];
      await pumpSettings(tester, shareData: (p) async => sharedCalls.add(p));

      var followerRequests = 0;
      var followingRequests = 0;
      MockDataService().requestOverride = (method, path) {
        if (method == 'GET' && path == '/users/1/followers') {
          followerRequests++;
        } else if (method == 'GET' && path == '/users/1/following') {
          followingRequests++;
        }
        return null;
      };

      await tapExport(tester);

      expect(followerRequests, 2);
      expect(followingRequests, 2);
      expect(sharedCalls, hasLength(1));

      final decoded = await decodeSharedJsonFile(sharedCalls.single);
      final followers = (decoded['followers'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      expect(followers, hasLength(25));
      expect(followers.first['username'], 'Follower.125');
      expect(followers.last['username'], 'Follower.101');
      for (final follower in followers) {
        expect(follower.containsKey('email'), isFalse);
      }

      final following = (decoded['following'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      expect(following, hasLength(23));
      expect(following.first['username'], 'Following.223');
      expect(following.last['username'], 'Following.201');
      for (final followed in following) {
        expect(followed.containsKey('email'), isFalse);
      }
    },
  );

  testWidgets(
    'exports exact multiples of the follow page size without truncating or duplicating',
    (tester) async {
      MockDataService().seedMockFollowers([
        for (var i = 0; i < 20; i++)
          {
            'id': 120 - i,
            'username': 'Runner.${120 - i}',
            'email': 'runner${120 - i}@epfl.ch',
            'role': 'student',
            'created_at': DateTime.utc(2026, 1, 1).toIso8601String(),
          },
      ]);

      final sharedCalls = <ShareParams>[];
      await pumpSettings(tester, shareData: (p) async => sharedCalls.add(p));

      var followerRequests = 0;
      MockDataService().requestOverride = (method, path) {
        if (method == 'GET' && path == '/users/1/followers') {
          followerRequests++;
        }
        return null;
      };

      await tapExport(tester);

      expect(followerRequests, 2);
      expect(sharedCalls, hasLength(1));
      final decoded = await decodeSharedJsonFile(sharedCalls.single);
      final followers = (decoded['followers'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      expect(followers, hasLength(20));
      expect(followers.map((u) => u['id']).toSet(), hasLength(20));
    },
  );

  testWidgets(
    'stops export and names followers when a subsequent follower page fails',
    (tester) async {
      MockDataService().seedMockFollowers([
        for (var i = 0; i < 25; i++)
          {
            'id': 125 - i,
            'username': 'Follower.${125 - i}',
            'role': 'student',
            'created_at': DateTime.utc(2026, 1, 1).toIso8601String(),
          },
      ]);

      final sharedCalls = <ShareParams>[];
      await pumpSettings(tester, shareData: (p) async => sharedCalls.add(p));

      var followerPageCalls = 0;
      MockDataService().requestOverride = (method, path) {
        if (method == 'GET' && path == '/users/1/followers') {
          followerPageCalls++;
          if (followerPageCalls == 2) {
            return http.Response('{"detail":"server error"}', 500);
          }
        }
        return null;
      };

      await tapExport(tester);

      expect(followerPageCalls, 2);
      expect(sharedCalls, isEmpty);
      expect(
        find.text(
          'Could not load followers for your data export. Please try again.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('exports every page of joined events from GET /users/me/events', (
    tester,
  ) async {
    final sharedCalls = <ShareParams>[];
    await pumpSettings(tester, shareData: (p) async => sharedCalls.add(p));

    var eventPageCalls = 0;
    MockDataService().requestOverride = (method, path) {
      if (method == 'GET' && path == '/users/me/events') {
        eventPageCalls++;
        if (eventPageCalls == 1) {
          return http.Response(
            json.encode({
              'data': [
                {
                  'id': 301,
                  'title': 'Lakefront Dawn Run',
                  'start_time': '2026-05-01T07:00:00Z',
                  'joined_at': '2026-04-20T10:00:00Z',
                },
                {
                  'id': 302,
                  'title': 'Campus Track Session',
                  'start_time': '2026-05-03T18:00:00Z',
                  'joined_at': '2026-04-21T11:30:00Z',
                },
              ],
              'meta': {'total': 3, 'limit': 2, 'offset': 0, 'has_more': true},
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response(
          json.encode({
            'data': [
              {
                'id': 303,
                'title': 'Dorigny Hill Tempo',
                'start_time': '2026-05-08T17:30:00Z',
                'joined_at': '2026-04-22T09:15:00Z',
              },
            ],
            'meta': {'total': 3, 'limit': 2, 'offset': 2, 'has_more': false},
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      return null;
    };

    await tapExport(tester);

    expect(eventPageCalls, 2);
    expect(sharedCalls, hasLength(1));
    final decoded = await decodeSharedJsonFile(sharedCalls.single);
    final joinedEvents = (decoded['joined_events'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    expect(joinedEvents.map((e) => e['id']), [301, 302, 303]);
    expect(joinedEvents.map((e) => e['joined_at']), [
      '2026-04-20T10:00:00Z',
      '2026-04-21T11:30:00Z',
      '2026-04-22T09:15:00Z',
    ]);
  });

  testWidgets(
    'stops export and names followers when pagination stalls with has_more true',
    (tester) async {
      final sharedCalls = <ShareParams>[];
      await pumpSettings(tester, shareData: (p) async => sharedCalls.add(p));

      MockDataService().requestOverride = (method, path) {
        if (method == 'GET' && path == '/users/1/followers') {
          return http.Response(
            json.encode({
              'data': [
                {
                  'id': 50,
                  'username': 'Alice.M',
                  'role': 'student',
                  'created_at': '2026-01-01T00:00:00Z',
                },
              ],
              'meta': {
                'total': 2,
                'limit': 1,
                'has_more': true,
                'next_cursor': null,
              },
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return null;
      };

      await tapExport(tester);

      expect(sharedCalls, isEmpty);
      expect(
        find.text(
          'Could not load followers for your data export. Please try again.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'stops export and names joined events when GET /users/me/events fails',
    (tester) async {
      final sharedCalls = <ShareParams>[];
      await pumpSettings(tester, shareData: (p) async => sharedCalls.add(p));

      MockDataService().requestOverride = (method, path) {
        if (method == 'GET' && path == '/users/me/events') {
          return http.Response('{"detail":"server error"}', 500);
        }
        return null;
      };

      await tapExport(tester);

      expect(sharedCalls, isEmpty);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(
        find.text(
          'Could not load joined events for your data export. Please try again.',
        ),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsOneWidget);
    },
  );
}
