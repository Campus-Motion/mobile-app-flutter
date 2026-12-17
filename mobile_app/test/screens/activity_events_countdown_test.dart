import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/screens/app/activity/index.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';

void main() {
  final mock = MockDataService();

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    ApiService.mockMode = true;
    mock.requestOverride = null;
    await AuthService().enterDemoMode();
  });

  tearDown(() async {
    mock.requestOverride = null;
    await AuthService().logout();
    ApiService.mockMode = false;
  });

  testWidgets(
    'ActivityIndexScreen Events tab shows the countdown only on upcoming events within 7 days',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 4200);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final now = DateTime.now();
      final todayStart = DateTime(now.year, now.month, now.day, 23, 59, 59);
      final threeDaysStart = DateTime(now.year, now.month, now.day + 3, 12, 0);
      final tenDaysStart = DateTime(now.year, now.month, now.day + 10, 12, 0);
      final pastStart = now.subtract(const Duration(days: 2));

      final eventsPayload = {
        'data': [
          {
            'id': 901,
            'title': 'Campus Evening Run',
            'body': 'Joined run today',
            'start_time': todayStart.toUtc().toIso8601String(),
            'end_time': todayStart
                .add(const Duration(hours: 1))
                .toUtc()
                .toIso8601String(),
            'participant_count': 5,
            'created_at': now
                .subtract(const Duration(days: 1))
                .toUtc()
                .toIso8601String(),
          },
          {
            'id': 902,
            'title': 'Dorigny Midweek Ride',
            'body': 'Joined event in 3 days',
            'start_time': threeDaysStart.toUtc().toIso8601String(),
            'end_time': threeDaysStart
                .add(const Duration(hours: 2))
                .toUtc()
                .toIso8601String(),
            'participant_count': 8,
            'created_at': now
                .subtract(const Duration(days: 1))
                .toUtc()
                .toIso8601String(),
          },
          {
            'id': 903,
            'title': 'Later Campus Trail',
            'body': 'Joined event in 10 days',
            'start_time': tenDaysStart.toUtc().toIso8601String(),
            'end_time': tenDaysStart
                .add(const Duration(hours: 2))
                .toUtc()
                .toIso8601String(),
            'participant_count': 3,
            'created_at': now
                .subtract(const Duration(days: 1))
                .toUtc()
                .toIso8601String(),
          },
          {
            'id': 904,
            'title': 'Past Track Session',
            'body': 'Already finished',
            'start_time': pastStart.toUtc().toIso8601String(),
            'end_time': pastStart
                .add(const Duration(hours: 1))
                .toUtc()
                .toIso8601String(),
            'participant_count': 10,
            'created_at': now
                .subtract(const Duration(days: 5))
                .toUtc()
                .toIso8601String(),
          },
        ],
      };

      // Every event is one the user joined: the Events tab lists only those.
      mock.requestOverride = (method, path) {
        if (method == 'GET' && path == '/users/me/events') {
          return http.Response(json.encode(eventsPayload), 200);
        }
        return null;
      };

      await tester.pumpWidget(
        MaterialApp(
          home: const ActivityIndexScreen(),
          onGenerateRoute: AppRoutes.generateRoute,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Events'));
      await tester.pumpAndSettle();

      expect(find.text('Campus Evening Run'), findsOneWidget);
      expect(find.text('Dorigny Midweek Ride'), findsOneWidget);
      expect(find.text('Later Campus Trail'), findsOneWidget);
      expect(find.text('Past Track Session'), findsOneWidget);

      // The countdown leads the tile's bottom line, within 7 days only.
      expect(find.textContaining(RegExp(r'^Today · ')), findsOneWidget);
      expect(find.textContaining(RegExp(r'^In 3 days · ')), findsOneWidget);
      expect(find.textContaining(RegExp(r'^In \d+ days')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
