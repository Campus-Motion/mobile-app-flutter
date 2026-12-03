import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/loop_route.dart';

void main() {
  group('LoopRoute.clampDistanceKm', () {
    test('returns default distance for null or non-finite values', () {
      expect(LoopRoute.clampDistanceKm(null), LoopRoute.defaultDistanceKm);
      expect(
        LoopRoute.clampDistanceKm(double.nan),
        LoopRoute.defaultDistanceKm,
      );
      expect(
        LoopRoute.clampDistanceKm(double.infinity),
        LoopRoute.defaultDistanceKm,
      );
    });

    test('clamps values to supported range', () {
      expect(LoopRoute.clampDistanceKm(0.2), LoopRoute.minDistanceKm);
      expect(LoopRoute.clampDistanceKm(12.5), 12.5);
      expect(LoopRoute.clampDistanceKm(50.0), LoopRoute.maxDistanceKm);
    });
  });
}
