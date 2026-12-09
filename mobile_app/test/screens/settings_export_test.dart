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
    MockDataService().resetMockOrganizations();
  });

  tearDown(() async {
    MockDataService().requestOverride = null;
    MockDataService().setMockUserProfile(userId: 1);
    MockDataService().resetMockHealth();
    MockDataService().resetMockActivities();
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
      final sensitive =
          json.decode(health['sensitive_data'] as String)
              as Map<String, dynamic>;
      expect(sensitive['weight_kg'], 68.5);
      expect(sensitive['height_cm'], 178.0);

      final activities = decoded['activities'] as List<dynamic>;
      expect(activities, hasLength(8));

      final followers = (decoded['followers'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      expect(followers.map((u) => u['username']), ['Camille.B', 'Marc.V']);
      for (final follower in followers) {
        expect(follower.containsKey('email'), isFalse);
      }

      final following = (decoded['following'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      expect(following.map((u) => u['username']), ['Sarah.L']);
      for (final followed in following) {
        expect(followed.containsKey('email'), isFalse);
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
    },
  );
}
