import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/user_preferences.dart';
import 'package:mobile_app/screens/app/activity/record.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/user_service.dart';
import 'package:mobile_app/widgets/app_button.dart';
import 'package:mobile_app/widgets/loop_route_card.dart';
import 'package:mobile_app/widgets/route_map.dart';
import 'package:mobile_app/widgets/workout_metrics_panel.dart';

/// Makes the screen fall back to its 5.0 km default target distance.
class _NoPreferencesUserService implements UserService {
  @override
  Future<UserPreferences> getPreferences() =>
      Future.error(Exception('Preferences unavailable'));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() async {
    ApiService.mockMode = true;
    await AuthService().enterDemoMode();
  });

  tearDown(() {
    ApiService.mockMode = false;
  });

  Future<void> openRouteSelection(
    WidgetTester tester, {
    UserService? users,
  }) async {
    tester.view.physicalSize = const Size(900, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(home: ActivityRecordScreen(userService: users)),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('mode_route_selection')),
    );
    await tester.pumpAndSettle();
  }

  Future<void> selectSport(WidgetTester tester, String key) async {
    final pill = find.byKey(ValueKey<String>('sport_pill_$key'));
    await tester.ensureVisible(pill);
    await tester.pumpAndSettle();
    await tester.tap(pill);
    await tester.pumpAndSettle();
  }

  const hint = 'Pick a route to start, or switch to Free mode.';
  final startButton = find.widgetWithText(AppButton, 'Start activity');
  const map1 = ValueKey<String>('planned_route_map_1');
  const map2 = ValueKey<String>('planned_route_map_2');

  bool canStart(WidgetTester tester) =>
      tester.widget<AppButton>(startButton).onPressed != null;

  Future<void> pickRoute(WidgetTester tester, int id) async {
    if (find.text('Route $id').evaluate().isEmpty) {
      await tester.tap(find.widgetWithText(AppButton, 'Find routes'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(ValueKey<String>('route_option_$id')));
    await tester.pumpAndSettle();
  }

  Future<void> tapButton(WidgetTester tester, String text) async {
    final button = find.widgetWithText(AppButton, text);
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pump();
  }

  testWidgets('finds routes, lists them and shows only the picked one', (
    tester,
  ) async {
    await openRouteSelection(tester, users: _NoPreferencesUserService());

    await tester.tap(find.widgetWithText(AppButton, 'Find routes'));
    await tester.pumpAndSettle();

    expect(find.text('Route 1'), findsOneWidget);
    expect(find.text('Route 2'), findsOneWidget);
    expect(find.text('Route 3'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('route_option_2')));
    await tester.pumpAndSettle();

    expect(find.text('Route 2 selected'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('route_option_1')), findsNothing);

    await tester.tap(
      find.byKey(const ValueKey<String>('route_choose_another')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Route 1'), findsOneWidget);
  });

  testWidgets('offers route suggestions for walking too', (tester) async {
    await openRouteSelection(tester, users: _NoPreferencesUserService());

    await selectSport(tester, 'walk');
    await tester.tap(find.widgetWithText(AppButton, 'Find routes'));
    await tester.pumpAndSettle();

    expect(find.text('Route 1'), findsOneWidget);
  });

  testWidgets('hides route selection for every sport except run and walk', (
    tester,
  ) async {
    await openRouteSelection(tester, users: _NoPreferencesUserService());
    expect(find.byType(LoopRouteCard), findsOneWidget);

    for (final sport in ['cycle', 'hike', 'swim', 'other']) {
      await selectSport(tester, sport);
      expect(find.byType(LoopRouteCard), findsNothing);
    }

    // Back to running: the card starts again as a free workout.
    await selectSport(tester, 'run');
    expect(find.byType(LoopRouteCard), findsOneWidget);
    expect(find.byType(Slider), findsNothing);
  });

  testWidgets('asks for a shorter distance above the planner limit', (
    tester,
  ) async {
    // Mock user preferences set the target distance to 15 km.
    await openRouteSelection(tester);

    expect(
      find.textContaining('currently support up to 12 km'),
      findsOneWidget,
    );
    final findButton = find.widgetWithText(AppButton, 'Find routes');
    expect(tester.widget<AppButton>(findButton).onPressed, isNull);
    expect(find.text('Route 1'), findsNothing);
  });

  testWidgets('starts only once a route is picked, and maps the pick', (
    tester,
  ) async {
    await openRouteSelection(tester, users: _NoPreferencesUserService());

    expect(canStart(tester), isFalse);
    expect(find.text(hint), findsOneWidget);
    expect(find.byType(RouteMap), findsNothing);

    await pickRoute(tester, 2);
    expect(canStart(tester), isTrue);
    expect(find.text(hint), findsNothing);
    expect(find.byKey(map2), findsOneWidget);

    // Clearing the pick removes the map and blocks the start again.
    await tester.tap(
      find.byKey(const ValueKey<String>('route_choose_another')),
    );
    await tester.pumpAndSettle();
    expect(canStart(tester), isFalse);
    expect(find.byType(RouteMap), findsNothing);

    // Another pick draws that route instead.
    await pickRoute(tester, 1);
    expect(find.byKey(map1), findsOneWidget);
    expect(find.byKey(map2), findsNothing);

    // Free mode needs no route.
    await tester.tap(find.byKey(const ValueKey<String>('mode_free_workout')));
    await tester.pumpAndSettle();
    expect(canStart(tester), isTrue);
    expect(find.text(hint), findsNothing);
  });

  testWidgets('shows the picked route above the timer while recording', (
    tester,
  ) async {
    await openRouteSelection(tester, users: _NoPreferencesUserService());
    await pickRoute(tester, 2);

    await tapButton(tester, 'Start activity');
    const workoutMap = ValueKey<String>('workout_route_map_2');
    expect(find.byType(LoopRouteCard), findsNothing);
    expect(find.byKey(workoutMap), findsOneWidget);
    expect(
      tester.widget<RouteMap>(find.byKey(workoutMap)).interactive,
      isFalse,
    );
    expect(
      tester.getBottomLeft(find.byKey(workoutMap)).dy,
      lessThan(tester.getTopLeft(find.byType(WorkoutMetricsPanel)).dy),
    );
    expect(find.text('Loop progress'), findsOneWidget);
    expect(find.text('0.00 / 5.0 km'), findsOneWidget);

    // Running defaults to 10 km/h.
    await tester.pump(const Duration(seconds: 18));
    expect(find.text('0.05 / 5.0 km'), findsOneWidget);

    await tapButton(tester, 'Pause');
    expect(find.byKey(workoutMap), findsOneWidget);

    await tapButton(tester, 'Finish');
    expect(find.text('Save activity'), findsOneWidget);
    expect(find.byType(RouteMap), findsNothing);
  });

  testWidgets('never maps a free workout or another sport', (tester) async {
    await openRouteSelection(tester, users: _NoPreferencesUserService());
    await pickRoute(tester, 2);

    // Switching to cycling drops route selection and the picked route.
    await selectSport(tester, 'cycle');
    await tapButton(tester, 'Start activity');
    expect(find.byType(RouteMap), findsNothing);
    await tapButton(tester, 'Pause');
    await tapButton(tester, 'Discard');

    await selectSport(tester, 'run');
    expect(canStart(tester), isTrue);
    await tapButton(tester, 'Start activity');
    expect(find.byType(RouteMap), findsNothing);
  });
}
