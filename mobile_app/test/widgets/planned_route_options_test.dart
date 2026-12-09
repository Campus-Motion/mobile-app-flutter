import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/planned_route.dart';
import 'package:mobile_app/widgets/app_button.dart';
import 'package:mobile_app/widgets/planned_route_options.dart';
import 'package:mobile_app/widgets/route_map.dart';

PlannedRoute _route(int id, double km) => PlannedRoute(
  id: id,
  lengthKm: km,
  gainM: 40,
  lossM: 40,
  meanDifficulty: 0.15,
  maxGradePct: 9.0,
  path: const [
    [46.5191, 6.5668],
    [46.5230, 6.5668],
    [46.5230, 6.5740],
  ],
  difficulty: const [],
);

Widget _wrap(Widget child) => MaterialApp(
  home: Scaffold(
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: child,
    ),
  ),
);

PlannedRouteOptions _options({
  String difficulty = 'moderate',
  List<PlannedRoute> routes = const [],
  PlannedRoute? selectedRoute,
  bool isLoading = false,
  bool hasSearched = false,
  String? errorMessage,
  ValueChanged<String>? onDifficultyChanged,
  VoidCallback? onFindRoutes,
  ValueChanged<PlannedRoute>? onSelect,
  VoidCallback? onClearSelection,
}) => PlannedRouteOptions(
  difficulty: difficulty,
  routes: routes,
  selectedRoute: selectedRoute,
  isLoading: isLoading,
  hasSearched: hasSearched,
  errorMessage: errorMessage,
  onDifficultyChanged: onDifficultyChanged ?? (_) {},
  onFindRoutes: onFindRoutes ?? () {},
  onSelect: onSelect ?? (_) {},
  onClearSelection: onClearSelection ?? () {},
);

void main() {
  group('PlannedRouteOptions', () {
    testWidgets('picks a difficulty and asks for routes', (tester) async {
      String? picked;
      var findCalls = 0;

      await tester.pumpWidget(
        _wrap(
          _options(
            onDifficultyChanged: (value) => picked = value,
            onFindRoutes: () => findCalls++,
          ),
        ),
      );

      expect(find.text('Easy'), findsOneWidget);
      expect(find.text('Moderate'), findsOneWidget);
      expect(find.text('Hard'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('difficulty_hard')));
      await tester.pump();
      expect(picked, 'hard');

      await tester.tap(find.widgetWithText(AppButton, 'Find routes'));
      await tester.pump();
      expect(findCalls, 1);
    });

    testWidgets('lists the routes and reports the one tapped', (tester) async {
      PlannedRoute? tapped;

      await tester.pumpWidget(
        _wrap(
          _options(
            routes: [_route(1, 4.9), _route(2, 5.1)],
            hasSearched: true,
            onSelect: (route) => tapped = route,
          ),
        ),
      );

      expect(find.text('Route 1'), findsOneWidget);
      expect(find.text('Route 2'), findsOneWidget);
      expect(find.text('4.9 km'), findsOneWidget);
      expect(find.byType(RouteMap), findsNothing);

      await tester.tap(find.byKey(const ValueKey<String>('route_option_2')));
      await tester.pump();
      expect(tapped?.id, 2);
    });

    testWidgets('shows only the selected route on a map and can clear it', (
      tester,
    ) async {
      var cleared = false;
      final routes = [_route(1, 4.9), _route(2, 5.1)];

      await tester.pumpWidget(
        _wrap(
          _options(
            routes: routes,
            selectedRoute: routes[1],
            hasSearched: true,
            onClearSelection: () => cleared = true,
          ),
        ),
      );

      expect(find.text('Route 2 selected'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('route_option_1')),
        findsNothing,
      );
      final map = tester.widget<RouteMap>(find.byType(RouteMap));
      expect(map.plannedPath, routes[1].latLngPath);

      await tester.tap(
        find.byKey(const ValueKey<String>('route_choose_another')),
      );
      await tester.pump();
      expect(cleared, isTrue);
    });

    testWidgets('shows the empty and error messages', (tester) async {
      await tester.pumpWidget(_wrap(_options(hasSearched: true)));
      expect(
        find.text('No routes found. Try another distance.'),
        findsOneWidget,
      );

      await tester.pumpWidget(
        _wrap(
          _options(hasSearched: true, errorMessage: 'Could not find routes.'),
        ),
      );
      expect(find.text('Could not find routes.'), findsOneWidget);
      expect(find.text('No routes found. Try another distance.'), findsNothing);
    });
  });
}
