import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/loop_route_service.dart';

void main() {
  setUp(() => ApiService.mockMode = true);
  tearDown(() => ApiService.mockMode = false);

  group('LoopRouteService.planRoutes', () {
    test('returns the routes of the mock route planner', () async {
      final routes = await LoopRouteService().planRoutes(
        distanceKm: 6.0,
        difficulty: 'hard',
      );

      expect(routes, hasLength(3));
      expect(routes.map((r) => r.id), [1, 2, 3]);
      for (final route in routes) {
        expect((route.lengthKm - 6.0).abs(), lessThan(0.5));
        expect(route.path.length, greaterThan(1));
        expect(route.difficulty.length, route.path.length - 1);
      }
    });
  });
}
