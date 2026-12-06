import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;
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
  bool failTimeout = false;
  final List<Activity> uploaded = <Activity>[];

  @override
  Future<Activity> createActivity(Activity activity) async {
    if (failTimeout) {
      throw TimeoutException('Request timed out');
    }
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
  Future<ActivityPage> getMyActivitiesPage({
    int limit = 20,
    String? cursor,
    String? type,
    DateTime? after,
    DateTime? before,
    bool? isPublic,
  }) async {
    if (failOffline) {
      throw TimeoutException('Offline');
    }
    return ActivityPage(
      items: List<Activity>.from(uploaded),
      hasMore: false,
      limit: limit,
    );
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

class _FailingWriteStorage extends FlutterSecureStorage {
  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => null;

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    throw PlatformException(code: 'write_failed', message: 'Keystore full');
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {}
}

void main() {
  final draftService = ActivityDraftService();

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    draftService.setStorageForTesting(const FlutterSecureStorage());
    ApiService.mockMode = true;
    await AuthService().enterDemoMode();
    await draftService.clearAll();
  });

  tearDown(() async {
    draftService.setStorageForTesting(const FlutterSecureStorage());
    await draftService.clearAll();
    ApiService.mockMode = false;
  });

  group('ActivityRecordScreen draft restoration and offline queue', () {
    testWidgets(
      'restores an in-progress workout and summary edits after recreating ActivityRecordScreen',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(home: ActivityRecordScreen(draftService: draftService)),
        );

        await tester.tap(
          find.byKey(const ValueKey<String>('sport_pill_cycle')),
        );
        await tester.pump();
        await tester.ensureVisible(find.text('Start activity'));
        await tester.tap(find.text('Start activity'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 6));
        await tester.tap(find.text('Pause'));
        await tester.pump();
        await tester.tap(find.text('Finish'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const ValueKey<String>('workout_title_field')),
          'Edited Summary Ride',
        );
        await tester.enterText(
          find.byKey(const ValueKey<String>('workout_notes_field')),
          'Saved before crash',
        );
        // Let debounce persist summary edits even before dispose.
        await tester.pump(const Duration(milliseconds: 500));

        final savedBeforeDispose = await draftService.loadDraft(userId: 1);
        expect(savedBeforeDispose, isNotNull);
        expect(savedBeforeDispose!.title, 'Edited Summary Ride');
        expect(savedBeforeDispose.notes, 'Saved before crash');

        // Recreate screen and restore the saved draft.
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

        expect(find.text('Edited Summary Ride'), findsOneWidget);
        expect(find.text('Saved before crash'), findsOneWidget);
      },
    );

    testWidgets(
      'disposing ActivityRecordScreen after session expires does not rewrite the cleared draft',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(home: ActivityRecordScreen(draftService: draftService)),
        );

        await tester.ensureVisible(find.text('Start activity'));
        await tester.tap(find.text('Start activity'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 6));

        // Simulate session expiration (token cleared + drafts erased) before route disposal.
        await ApiService().clearToken();
        await draftService.clearAll();

        await tester.pumpWidget(const MaterialApp(home: Scaffold()));
        await tester.pumpAndSettle();

        expect(await draftService.loadDraft(), isNull);
      },
    );

    testWidgets(
      'does not acknowledge offline save or pop when durable storage write fails',
      (tester) async {
        final fakeService = _ControllableActivityService()..failOffline = true;
        draftService.setStorageForTesting(_FailingWriteStorage());

        await tester.pumpWidget(
          MaterialApp(
            home: ActivityRecordScreen(
              activityService: fakeService,
              draftService: draftService,
            ),
          ),
        );

        await tester.ensureVisible(find.text('Start activity'));
        await tester.tap(find.text('Start activity'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 3));
        await tester.tap(find.text('Pause'));
        await tester.pump();
        await tester.tap(find.text('Finish'));
        await tester.pumpAndSettle();

        final saveButton = find.widgetWithText(AppButton, 'Save activity');
        await tester.ensureVisible(saveButton);
        await tester.tap(saveButton);
        await tester.pumpAndSettle();

        expect(find.byType(ActivityRecordScreen), findsOneWidget);
        expect(
          find.text('Could not save activity locally. Please try again.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'keeps workout on summary screen without silently enqueuing when POST times out',
      (tester) async {
        final fakeService = _ControllableActivityService()
          ..failOffline = false
          ..failTimeout = true;

        await tester.pumpWidget(
          MaterialApp(
            home: ActivityRecordScreen(
              activityService: fakeService,
              draftService: draftService,
            ),
          ),
        );

        await tester.ensureVisible(find.text('Start activity'));
        await tester.tap(find.text('Start activity'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 3));
        await tester.tap(find.text('Pause'));
        await tester.pump();
        await tester.tap(find.text('Finish'));
        await tester.pumpAndSettle();

        final saveButton = find.widgetWithText(AppButton, 'Save activity');
        await tester.ensureVisible(saveButton);
        await tester.tap(saveButton);
        await tester.pumpAndSettle();

        expect(find.byType(ActivityRecordScreen), findsOneWidget);
        expect(
          find.text(
            'The request timed out. Check your activities before retrying.',
          ),
          findsOneWidget,
        );
        expect(await draftService.getPendingActivities(userId: 1), isEmpty);
        expect(await draftService.loadDraft(userId: 1), isNotNull);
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

        await tester.ensureVisible(find.text('Start activity'));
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

        expect(find.byType(ActivityRecordScreen), findsNothing);
        expect(await draftService.loadDraft(userId: 1), isNull);
        final queued = await draftService.getPendingActivities(userId: 1);
        expect(queued.length, 1);
        expect(queued.first.title, 'Offline Forest Run');
        expect(queued.first.isPublic, isFalse);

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
        expect(await draftService.getPendingActivities(userId: 1), isEmpty);
      },
    );
  });
}
