import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/planned_route.dart';

void main() {
  group('PlannedRoute.fromJson', () {
    test('parses a route returned by the planner', () {
      final route = PlannedRoute.fromJson({
        'id': 2,
        'length_km': 4.91,
        'gain_m': 50,
        'loss_m': 49,
        'mean_difficulty': 0.168,
        'max_grade_pct': 10.2,
        'path': [
          [46.5191, 6.5668],
          [46.5200, 6.5700],
        ],
        'difficulty': [0.1],
      });

      expect(route.id, 2);
      expect(route.lengthKm, 4.91);
      expect(route.gainM, 50);
      expect(route.lossM, 49);
      expect(route.meanDifficulty, 0.168);
      expect(route.maxGradePct, 10.2);
      expect(route.path, [
        [46.5191, 6.5668],
        [46.5200, 6.5700],
      ]);
      expect(route.difficulty, [0.1]);
    });

    test('defaults optional fields so older payloads still parse', () {
      final route = PlannedRoute.fromJson({'id': 1, 'length_km': 5});

      expect(route.lengthKm, 5.0);
      expect(route.gainM, 0);
      expect(route.lossM, 0);
      expect(route.meanDifficulty, 0.0);
      expect(route.maxGradePct, 0.0);
      expect(route.path, isEmpty);
      expect(route.difficulty, isEmpty);
    });
  });
}
