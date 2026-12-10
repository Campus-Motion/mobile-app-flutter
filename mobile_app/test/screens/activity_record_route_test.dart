import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/activity.dart';
import 'package:mobile_app/models/waypoint.dart';
import 'package:mobile_app/models/workout_draft.dart';
import 'package:mobile_app/screens/app/activity/record.dart';
import 'package:mobile_app/services/activity_draft_service.dart';
import 'package:mobile_app/services/activity_service.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/location_service.dart';
import 'package:mobile_app/widgets/app_button.dart';

class _FakeLocationService implements LocationService {
  bool grant;
  bool available;
  Completer<bool>? permissionCompleter;
  int permissionCalls = 0;
  int checkCalls = 0;

  /// When set, [hasPermission] waits for it, to simulate a slow check.
  Completer<bool>? checkGate;
  int streamCalls = 0;
  final StreamController<Waypoint> controller =
      StreamController<Waypoint>.broadcast();

  _FakeLocationService({
    this.grant = true,
    this.available = true,
    this.permissionCompleter,
  });

  @override
  Future<bool> requestPermission() async {
    permissionCalls++;
    if (permissionCompleter != null) {
      return permissionCompleter!.future;
    }
    return grant;
  }

  @override
  Future<bool> hasPermission() async {
    checkCalls++;
    if (checkGate != null) return checkGate!.future;
    return available;
  }

  @override
  Stream<Waypoint> positionStream() {
    streamCalls++;
    return controller.stream;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeActivityService implements ActivityService {
  final bool failWaypoints;
  final List<Activity> created = [];
  final List<(int, List<Waypoint>)> routeCalls = [];

  /// When set, [addRecordedRoute] waits for it, to simulate a slow upload.
  Completer<void>? uploadGate;

  _FakeActivityService({this.failWaypoints = false});

  @override
  Future<Activity> createActivity(Activity activity) async {
    created.add(activity);
    return Activity(
      id: 42,
      title: activity.title,
      type: activity.type,
      userId: activity.userId,
      isPublic: activity.isPublic,
      createdAt: activity.createdAt,
      duration: activity.duration,
      distanceKm: activity.distanceKm,
    );
  }

  @override
  Future<void> addRecordedRoute(int activityId, List<Waypoint> route) async {
    routeCalls.add((activityId, List.of(route)));
    if (uploadGate != null) await uploadGate!.future;
    if (failWaypoints) throw Exception('Failed to add waypoints');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Waypoint _fix(double latitude) => Waypoint(
  id: 0,
  sequenceOrder: 0,
  recordedAt: DateTime.utc(2026, 12, 3, 12),
  latitude: latitude,
  longitude: 6.566,
  altitudeM: 400,
);

final Finder _routeSwitch = find.descendant(
  of: find.byKey(const ValueKey<String>('record_route_switch')),
  matching: find.byType(SwitchListTile),
);

void main() {
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    await ActivityDraftService().clearAll();
    ApiService.mockMode = true;
    await AuthService().enterDemoMode();
  });

  int? userId() => AuthService().currentUser?.id;
  const notice = 'Record your route?';

  tearDown(() {
    ApiService.mockMode = false;
  });

  Future<void> pumpScreen(
    WidgetTester tester,
    _FakeLocationService location,
    _FakeActivityService activities,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: ActivityRecordScreen(
          activityService: activities,
          locationService: location,
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.tap(find.text(text));
    await tester.pump();
  }

  /// Turns the switch on, accepting the first-time notice when it appears.
  Future<void> turnOnRoute(WidgetTester tester) async {
    await tester.tap(_routeSwitch);
    await tester.pumpAndSettle();
    if (find.text(notice).evaluate().isNotEmpty) {
      await tester.tap(find.text('Turn on'));
      await tester.pumpAndSettle();
    }
  }

  Future<void> finishAndSave(WidgetTester tester) async {
    await tapText(tester, 'Pause');
    await tapText(tester, 'Finish');
    await tester.pumpAndSettle();
    await tapText(tester, 'Save activity');
    await tester.pumpAndSettle();
  }

  group('ActivityRecordScreen route recording', () {
    testWidgets(
      'with the switch off, never asks for location and saves no waypoints',
      (tester) async {
        final location = _FakeLocationService();
        final activities = _FakeActivityService();
        await pumpScreen(tester, location, activities);

        expect(tester.widget<SwitchListTile>(_routeSwitch).value, isFalse);
        await tapText(tester, 'Start activity');
        await tester.pump(const Duration(seconds: 3));
        await finishAndSave(tester);

        expect(find.text(notice), findsNothing);
        expect(location.permissionCalls, 0);
        expect(location.checkCalls, 0);
        expect(location.streamCalls, 0);
        expect(activities.created, hasLength(1));
        expect(activities.created.single.distanceKm, greaterThan(0));
        expect(activities.routeCalls, isEmpty);
      },
    );

    testWidgets('a denied permission leaves the switch off with a reason', (
      tester,
    ) async {
      final location = _FakeLocationService(grant: false);
      await pumpScreen(tester, location, _FakeActivityService());

      await turnOnRoute(tester);

      expect(location.permissionCalls, 1);
      expect(tester.widget<SwitchListTile>(_routeSwitch).value, isFalse);
      expect(
        find.text(
          'Location is disabled for Campus Motion in your phone settings.',
        ),
        findsOneWidget,
      );
      expect(find.byType(SnackBar), findsNothing);
      expect(
        await ActivityDraftService().loadRecordRoute(userId: userId()),
        isFalse,
      );
    });

    testWidgets(
      'saves ordered waypoints without paused points and GPS distance',
      (tester) async {
        final location = _FakeLocationService();
        final activities = _FakeActivityService();
        await pumpScreen(tester, location, activities);

        await turnOnRoute(tester);
        expect(tester.widget<SwitchListTile>(_routeSwitch).value, isTrue);
        await tapText(tester, 'Start activity');
        expect(tester.widget<SwitchListTile>(_routeSwitch).onChanged, isNull);
        expect(tester.widget<SwitchListTile>(_routeSwitch).value, isTrue);
        expect(find.text('Recording your route'), findsOneWidget);

        location.controller.add(_fix(46.519));
        await tester.pump();
        location.controller.add(_fix(46.520));
        await tester.pump();
        await tester.pump(const Duration(seconds: 2));

        await tapText(tester, 'Pause');
        expect(location.controller.hasListener, isFalse);
        expect(tester.widget<SwitchListTile>(_routeSwitch).onChanged, isNull);
        location.controller.add(_fix(46.600));
        await tester.pump();

        await tapText(tester, 'Resume');
        location.controller.add(_fix(46.700));
        await tester.pump();

        await finishAndSave(tester);

        expect(location.permissionCalls, 1);
        expect(activities.created.single.isPublic, isFalse);
        // Only the stretch before the pause counts: about 0.11 km.
        expect(activities.created.single.distanceKm, closeTo(0.111, 0.002));
        final (activityId, route) = activities.routeCalls.single;
        expect(activityId, 42);
        expect(route.map((w) => w.sequenceOrder), [1, 2, 3]);
        expect(route.map((w) => w.latitude), [46.519, 46.520, 46.700]);
      },
    );

    testWidgets(
      'losing location keeps collected points and estimates the distance',
      (tester) async {
        final location = _FakeLocationService();
        final activities = _FakeActivityService();
        await pumpScreen(tester, location, activities);

        await turnOnRoute(tester);
        await tapText(tester, 'Start activity');
        location.controller.add(_fix(46.519));
        await tester.pump();
        location.controller.addError(Exception('Permission revoked'));
        await tester.pump();
        expect(location.controller.hasListener, isFalse);
        expect(tester.widget<SwitchListTile>(_routeSwitch).value, isFalse);
        expect(find.text('Not recording this workout'), findsOneWidget);

        await tester.pump(const Duration(seconds: 3));
        await finishAndSave(tester);

        expect(activities.created.single.distanceKm, greaterThan(0));
        expect(activities.routeCalls.single.$2, hasLength(1));
        expect(find.byType(SnackBar), findsNothing);
      },
    );

    testWidgets(
      'without a usable fix the distance falls back to the estimate',
      (tester) async {
        final location = _FakeLocationService();
        final activities = _FakeActivityService();
        await pumpScreen(tester, location, activities);
        await turnOnRoute(tester);
        await tapText(tester, 'Start activity');

        await tester.pump(const Duration(seconds: 29));
        expect(find.text('Recording your route'), findsOneWidget);
        await tester.pump(const Duration(seconds: 11));
        expect(
          find.text('Waiting for GPS, distance estimated'),
          findsOneWidget,
        );

        await finishAndSave(tester);

        // 40 s at the default running speed (10 km/h), no route points.
        expect(activities.created.single.distanceKm, closeTo(40 / 360, 0.003));
        expect(activities.routeCalls, isEmpty);
      },
    );

    testWidgets('after a fix, a pause in fixes counts as standing still', (
      tester,
    ) async {
      final location = _FakeLocationService();
      final activities = _FakeActivityService();
      await pumpScreen(tester, location, activities);
      await turnOnRoute(tester);
      await tapText(tester, 'Start activity');

      location.controller.add(_fix(46.519));
      await tester.pump();
      await tester.pump(const Duration(seconds: 60));
      expect(find.text('Recording your route'), findsOneWidget);
      location.controller.add(_fix(46.520));
      await tester.pump();

      await finishAndSave(tester);

      // Only the GPS distance between the two fixes, about 0.11 km.
      expect(activities.created.single.distanceKm, closeTo(0.111, 0.002));
    });

    testWidgets('cancels the position subscription on discard', (tester) async {
      final location = _FakeLocationService();
      await pumpScreen(tester, location, _FakeActivityService());

      await turnOnRoute(tester);
      await tapText(tester, 'Start activity');
      expect(location.controller.hasListener, isTrue);
      await tapText(tester, 'Pause');
      await tapText(tester, 'Resume');
      expect(location.controller.hasListener, isTrue);
      await tapText(tester, 'Pause');
      await tapText(tester, 'Discard');

      expect(location.controller.hasListener, isFalse);
    });

    testWidgets('cancels the position subscription on dispose', (tester) async {
      final location = _FakeLocationService();
      await pumpScreen(tester, location, _FakeActivityService());

      await turnOnRoute(tester);
      await tapText(tester, 'Start activity');
      expect(location.controller.hasListener, isTrue);

      await tester.pumpWidget(const SizedBox());

      expect(location.controller.hasListener, isFalse);
    });

    testWidgets(
      'a failed route upload keeps the saved activity and explains it',
      (tester) async {
        final location = _FakeLocationService();
        final activities = _FakeActivityService(failWaypoints: true);
        await pumpScreen(tester, location, activities);

        await turnOnRoute(tester);
        await tapText(tester, 'Start activity');
        location.controller.add(_fix(46.519));
        await tester.pump();
        location.controller.add(_fix(46.520));
        await tester.pump();
        await finishAndSave(tester);

        expect(activities.created, hasLength(1));
        expect(activities.routeCalls, hasLength(1));
        expect(
          find.text('Activity saved, but its route could not be uploaded.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'locked switch shows the actual recording state for both on and off',
      (tester) async {
        final location = _FakeLocationService();
        await pumpScreen(tester, location, _FakeActivityService());

        // Start with route recording off.
        await tapText(tester, 'Start activity');
        expect(tester.widget<SwitchListTile>(_routeSwitch).onChanged, isNull);
        expect(tester.widget<SwitchListTile>(_routeSwitch).value, isFalse);
        expect(find.text('Not recording this workout'), findsOneWidget);
        expect(find.text('Recording your route'), findsNothing);

        await tapText(tester, 'Pause');
        await tapText(tester, 'Discard');

        // Turn route recording on and start again.
        await turnOnRoute(tester);
        await tapText(tester, 'Start activity');
        expect(tester.widget<SwitchListTile>(_routeSwitch).onChanged, isNull);
        expect(tester.widget<SwitchListTile>(_routeSwitch).value, isTrue);
        expect(find.text('Recording your route'), findsOneWidget);
        expect(find.text('Not recording this workout'), findsNothing);

        await tapText(tester, 'Pause');
        expect(tester.widget<SwitchListTile>(_routeSwitch).value, isTrue);
        expect(find.text('Recording your route'), findsOneWidget);
        await tapText(tester, 'Discard');
      },
    );

    testWidgets(
      'resuming a saved draft aligns the locked switch with not tracking',
      (tester) async {
        await ActivityDraftService().saveRecordRoute(
          userId: userId(),
          enabled: true,
        );
        await ActivityDraftService().saveDraft(
          WorkoutDraft(
            userId: userId(),
            sportType: 'run',
            elapsedSeconds: 120,
            distanceKm: 0.4,
            isSummarizing: false,
            title: '',
            notes: '',
            isPublic: false,
            savedAt: DateTime.utc(2026, 12, 7, 10),
          ),
        );

        await pumpScreen(
          tester,
          _FakeLocationService(),
          _FakeActivityService(),
        );
        await tester.pumpAndSettle();

        expect(tester.widget<SwitchListTile>(_routeSwitch).value, isTrue);
        await tapText(tester, 'Resume');

        expect(tester.widget<SwitchListTile>(_routeSwitch).onChanged, isNull);
        expect(tester.widget<SwitchListTile>(_routeSwitch).value, isFalse);
        expect(find.text('Not recording this workout'), findsOneWidget);

        await tapText(tester, 'Discard');
      },
    );

    testWidgets(
      'disables Start activity while waiting for location permission',
      (tester) async {
        final completer = Completer<bool>();
        final location = _FakeLocationService(permissionCompleter: completer);
        await pumpScreen(tester, location, _FakeActivityService());

        await tester.tap(_routeSwitch);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Turn on'));
        await tester.pump();

        final startButton = tester.widget<AppButton>(
          find.ancestor(
            of: find.text('Start activity'),
            matching: find.byType(AppButton),
          ),
        );
        expect(startButton.onPressed, isNull);

        completer.complete(true);
        await tester.pumpAndSettle();

        final enabledStartButton = tester.widget<AppButton>(
          find.ancestor(
            of: find.text('Start activity'),
            matching: find.byType(AppButton),
          ),
        );
        expect(enabledStartButton.onPressed, isNotNull);
        expect(tester.widget<SwitchListTile>(_routeSwitch).value, isTrue);
        expect(
          await ActivityDraftService().loadRecordRoute(userId: userId()),
          isTrue,
        );
      },
    );
  });

  group('ActivityRecordScreen remembered route choice', () {
    testWidgets('Start waits for the remembered choice before recording', (
      tester,
    ) async {
      await ActivityDraftService().saveRecordRoute(
        userId: userId(),
        enabled: true,
      );
      final gate = Completer<bool>();
      final location = _FakeLocationService()..checkGate = gate;
      await pumpScreen(tester, location, _FakeActivityService());

      // Tapped while the remembered "on" is still being checked.
      await tapText(tester, 'Start activity');
      expect(location.streamCalls, 0);

      gate.complete(true);
      await tester.pump();
      await tester.pump();

      expect(location.streamCalls, 1);
      expect(find.text('Recording your route'), findsOneWidget);
      await tapText(tester, 'Pause');
      await tapText(tester, 'Discard');
    });

    testWidgets('a save that outlasts its session keeps the new draft', (
      tester,
    ) async {
      final location = _FakeLocationService();
      final activities = _FakeActivityService()..uploadGate = Completer<void>();
      await pumpScreen(tester, location, activities);
      await turnOnRoute(tester);
      await tapText(tester, 'Start activity');
      location.controller.add(_fix(46.519));
      await tester.pump();
      await tapText(tester, 'Pause');
      await tapText(tester, 'Finish');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Save activity'));
      await tester.tap(find.text('Save activity'));
      await tester.pump();
      expect(activities.routeCalls, hasLength(1));

      // The session ends during the upload and another workout's draft is
      // saved before the upload finishes.
      final drafts = ActivityDraftService();
      await drafts.clearAll();
      final replacement = WorkoutDraft(
        userId: userId(),
        sportType: 'walk',
        elapsedSeconds: 60,
        distanceKm: 0.1,
        isSummarizing: false,
        title: '',
        notes: '',
        savedAt: DateTime.utc(2026, 12, 10, 16),
      );
      await drafts.saveDraft(replacement);
      activities.uploadGate!.complete();
      await tester.pumpAndSettle();

      expect(await drafts.loadDraft(userId: userId()), isNotNull);
    });

    testWidgets('swimming and Other offer no route recording', (tester) async {
      final location = _FakeLocationService();
      await pumpScreen(tester, location, _FakeActivityService());
      await turnOnRoute(tester);

      for (final sport in ['swim', 'other']) {
        final pill = find.byKey(ValueKey<String>('sport_pill_$sport'));
        await tester.ensureVisible(pill);
        await tester.tap(pill);
        await tester.pump();
        expect(_routeSwitch, findsNothing);
      }

      // The remembered "on" stays for other sports but records nothing here.
      await tapText(tester, 'Start activity');
      expect(location.streamCalls, 0);
      await tapText(tester, 'Pause');
      await tapText(tester, 'Discard');
    });

    testWidgets('the first turn-on shows a notice; Not now keeps it off', (
      tester,
    ) async {
      final location = _FakeLocationService();
      await pumpScreen(tester, location, _FakeActivityService());

      await tester.tap(_routeSwitch);
      await tester.pumpAndSettle();
      expect(find.text(notice), findsOneWidget);
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();

      expect(tester.widget<SwitchListTile>(_routeSwitch).value, isFalse);
      expect(location.permissionCalls, 0);
      expect(
        await ActivityDraftService().loadRecordRoute(userId: userId()),
        isFalse,
      );

      // The notice is shown only once.
      await tester.tap(_routeSwitch);
      await tester.pumpAndSettle();
      expect(find.text(notice), findsNothing);
      expect(location.permissionCalls, 1);
      expect(tester.widget<SwitchListTile>(_routeSwitch).value, isTrue);
    });

    testWidgets('closing the notice changes and remembers nothing', (
      tester,
    ) async {
      final location = _FakeLocationService();
      await pumpScreen(tester, location, _FakeActivityService());

      await tester.tap(_routeSwitch);
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(find.text(notice), findsNothing);
      expect(tester.widget<SwitchListTile>(_routeSwitch).value, isFalse);
      expect(location.permissionCalls, 0);
      expect(
        await ActivityDraftService().loadRecordRoute(userId: userId()),
        isNull,
      );
    });

    testWidgets('restores the last position without asking again', (
      tester,
    ) async {
      final location = _FakeLocationService();
      await pumpScreen(tester, location, _FakeActivityService());
      await turnOnRoute(tester);
      expect(location.permissionCalls, 1);

      await tester.pumpWidget(const SizedBox());
      await pumpScreen(tester, location, _FakeActivityService());
      await tester.pumpAndSettle();

      expect(tester.widget<SwitchListTile>(_routeSwitch).value, isTrue);
      expect(location.checkCalls, 1);
      expect(location.permissionCalls, 1);
      expect(find.text(notice), findsNothing);

      // Turning it off is remembered too.
      await tester.tap(_routeSwitch);
      await tester.pumpAndSettle();
      expect(
        await ActivityDraftService().loadRecordRoute(userId: userId()),
        isFalse,
      );
    });

    testWidgets('a remembered on shows off once location is turned off', (
      tester,
    ) async {
      await ActivityDraftService().saveRecordRoute(
        userId: userId(),
        enabled: true,
      );
      final location = _FakeLocationService(available: false);
      await pumpScreen(tester, location, _FakeActivityService());
      await tester.pumpAndSettle();

      expect(tester.widget<SwitchListTile>(_routeSwitch).value, isFalse);
      expect(location.checkCalls, 1);
      expect(location.permissionCalls, 0);
      expect(
        await ActivityDraftService().loadRecordRoute(userId: userId()),
        isFalse,
      );
    });
  });
}
