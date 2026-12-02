import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/planned_route.dart';
import 'package:mobile_app/widgets/app_card.dart';
import 'package:mobile_app/widgets/loop_route_card.dart';

Widget _wrap(Widget child) => MaterialApp(
  home: Scaffold(
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: child,
    ),
  ),
);

void main() {
  group('LoopRouteCard', () {
    testWidgets('toggles between Free workout and Route selection modes', (
      tester,
    ) async {
      bool? latestMode;

      await tester.pumpWidget(
        _wrap(
          LoopRouteCard(
            isLoopMode: false,
            targetDistanceKm: 5.0,
            onModeChanged: (val) => latestMode = val,
            onDistanceChanged: (_) {},
            child: const Text('Route suggestions'),
          ),
        ),
      );

      expect(find.byType(AppCard), findsOneWidget);
      expect(find.text('Free workout'), findsOneWidget);
      expect(find.text('Route selection'), findsOneWidget);
      expect(find.byType(Slider), findsNothing);
      expect(find.text('Route suggestions'), findsNothing);

      await tester.tap(
        find.byKey(const ValueKey<String>('mode_route_selection')),
      );
      await tester.pump();
      expect(latestMode, isTrue);

      await tester.tap(find.byKey(const ValueKey<String>('mode_free_workout')));
      await tester.pump();
      expect(latestMode, isFalse);
    });

    testWidgets(
      'shows the distance slider and the child in Route selection mode',
      (tester) async {
        double? changedDistance;

        await tester.pumpWidget(
          _wrap(
            LoopRouteCard(
              isLoopMode: true,
              targetDistanceKm: 8.5,
              onModeChanged: (_) {},
              onDistanceChanged: (val) => changedDistance = val,
              child: const Text('Route suggestions'),
            ),
          ),
        );

        expect(find.text('Target distance'), findsOneWidget);
        expect(find.text('8.5 km'), findsOneWidget);
        expect(find.text('Route suggestions'), findsOneWidget);

        final sliderFinder = find.byKey(
          const ValueKey<String>('loop_distance_slider'),
        );
        final slider = tester.widget<Slider>(sliderFinder);
        expect(slider.min, 1.0);
        expect(slider.max, 30.0);
        expect(slider.value, 8.5);

        await tester.drag(sliderFinder, const Offset(80, 0));
        await tester.pump();
        expect(changedDistance, isNotNull);
        expect(changedDistance, greaterThan(8.5));
      },
    );

    testWidgets('warns above the planner limit and only then', (tester) async {
      Future<void> pumpAt(double km) => tester.pumpWidget(
        _wrap(
          LoopRouteCard(
            isLoopMode: true,
            targetDistanceKm: km,
            onModeChanged: (_) {},
            onDistanceChanged: (_) {},
          ),
        ),
      );
      final warning = find.byKey(
        const ValueKey<String>('route_distance_limit'),
      );

      await pumpAt(PlannedRoute.maxDistanceKm);
      expect(warning, findsNothing);

      await pumpAt(PlannedRoute.maxDistanceKm + 0.5);
      expect(warning, findsOneWidget);
      expect(
        find.text(
          'Route suggestions currently support up to 12 km. '
          'Lower the target distance.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('disables the controls while busy', (tester) async {
      var modeChanged = false;
      var distanceChanged = false;

      await tester.pumpWidget(
        _wrap(
          LoopRouteCard(
            isLoopMode: true,
            targetDistanceKm: 5.0,
            isBusy: true,
            onModeChanged: (_) => modeChanged = true,
            onDistanceChanged: (_) => distanceChanged = true,
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey<String>('mode_free_workout')));
      await tester.drag(
        find.byKey(const ValueKey<String>('loop_distance_slider')),
        const Offset(80, 0),
      );
      await tester.pump();

      expect(modeChanged, isFalse);
      expect(distanceChanged, isFalse);
    });

    testWidgets(
      'meets 48x48 tap targets and renders without overflow on a 320px wide screen',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          _wrap(
            LoopRouteCard(
              isLoopMode: true,
              targetDistanceKm: 15.0,
              onModeChanged: (_) {},
              onDistanceChanged: (_) {},
            ),
          ),
        );

        expect(tester.takeException(), isNull);

        for (final finder in [
          find.byKey(const ValueKey<String>('mode_free_workout')),
          find.byKey(const ValueKey<String>('mode_route_selection')),
        ]) {
          final size = tester.getSize(finder);
          expect(size.width, greaterThanOrEqualTo(48.0));
          expect(size.height, greaterThanOrEqualTo(48.0));
        }
      },
    );
  });
}
