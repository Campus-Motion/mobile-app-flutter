import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_app/models/activity.dart';
import 'package:mobile_app/screens/app/activity/index.dart';
import 'package:mobile_app/screens/app/activity/record.dart';
import 'package:mobile_app/services/activity_draft_service.dart';
import 'package:mobile_app/services/activity_service.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/widgets/app_button.dart';

class _ControllableActivityService implements ActivityService {
  bool failOffline = true;
  final List<Activity> uploaded = <Activity>[];

  @override
  Future<Activity> createActivity(Activity activity) async {
    if (failOffline) {
      throw http.ClientException('No network connection');
    }
    final saved = Activity(
      id: uploaded.length + 100,
      title: activity.title,
      type: activity.type,
      userId: activity.userId,
      isPublic: activity.isPublic,
      createdAt: activity.createdAt,
      duration: activity.duration,
      distanceKm: activity.distanceKm,
      body: activity.body,
    );
    uploaded.add(saved);
    return saved;
  }

  @override
  Future<List<Activity>> getActivities({
    int? limit,
    int? cursor,
    String? type,
    bool? public,
  }) async {
    if (failOffline) {
      throw TimeoutException('Offline');
    }
    return List<Activity>.from(uploaded);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final draftService = ActivityDraftService();

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    ApiService.mockMode = true;
    await AuthService().enterDemoMode();
    await draftService.clearAll();
  });

  tearDown(() async {
    await draftService.clearAll();
    ApiService.mockMode = false;
  });

  group('ActivityRecordScreen draft restoration', () {
    testWidgets(
      'restores an in-progress workout after recreating ActivityRecordScreen',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(home: ActivityRecordScreen(draftService: draftService)),
        );

        await tester.tap(
          find.byKey(const ValueKey<String>('sport_pill_cycle')),
        );
        await tester.pump();
        await tester.tap(find.text('Start activity'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 6));

        // Simulate app/screen recreation while the workout is active.
        await tester.pumpWidget(const MaterialApp(home: Scaffold()));
        await tester.pumpAndSettle();

        await tester.pumpWidget(
          MaterialApp(home: ActivityRecordScreen(draftService: draftService)),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey<String>('workout_draft_banner')),
          findsOneWidget,
        );
        expect(find.text('Unfinished workout found'), findsOneWidget);
        expect(
          find.text('Cycle - 00:06 saved on this device.'),
          findsOneWidget,
        );

        await tester.tap(find.widgetWithText(AppButton, 'Resume'));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey<String>('workout_draft_banner')),
          findsNothing,
        );
        expect(find.text('Paused'), findsOneWidget);
        expect(find.text('00:06'), findsOneWidget);
      },
    );

    testWidgets(
      'queues workout locally when createActivity fails offline and syncs on ActivityIndexScreen when back online',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final fakeService = _ControllableActivityService()..failOffline = true;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<bool>(
                      builder: (_) => ActivityRecordScreen(
                        activityService: fakeService,
                        draftService: draftService,
                      ),
                    ),
                  ),
                  child: const Text('Open Record'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Record'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Start activity'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 5));
        await tester.tap(find.text('Pause'));
        await tester.pump();
        await tester.tap(find.text('Finish'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const ValueKey<String>('workout_title_field')),
          'Offline Forest Run',
        );

        final saveButton = find.widgetWithText(AppButton, 'Save activity');
        await tester.ensureVisible(saveButton);
        await tester.tap(saveButton);
        await tester.pumpAndSettle();

        // Screen popped cleanly, draft cleared, activity queued locally as private.
        expect(find.byType(ActivityRecordScreen), findsNothing);
        expect(await draftService.loadDraft(), isNull);
        final queued = await draftService.getPendingActivities();
        expect(queued.length, 1);
        expect(queued.first.title, 'Offline Forest Run');
        expect(queued.first.isPublic, isFalse);

        // Opening ActivityIndexScreen while still offline shows the pending banner.
        await tester.pumpWidget(
          MaterialApp(
            home: ActivityIndexScreen(
              activityService: fakeService,
              draftService: draftService,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey<String>('pending_sync_card')),
          findsOneWidget,
        );
        expect(find.text('1 activity waiting to sync'), findsOneWidget);

        // Connectivity returns and tapping Sync now uploads the activity.
        fakeService.failOffline = false;
        await tester.tap(find.widgetWithText(AppButton, 'Sync now'));
        await tester.pumpAndSettle();

        expect(fakeService.uploaded.length, 1);
        expect(fakeService.uploaded.first.title, 'Offline Forest Run');
        expect(
          find.byKey(const ValueKey<String>('pending_sync_card')),
          findsNothing,
        );
        expect(find.text('Offline Forest Run'), findsOneWidget);
        expect(await draftService.getPendingActivities(), isEmpty);
      },
    );
  });
}
