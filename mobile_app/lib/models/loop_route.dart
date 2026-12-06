/// Target-distance bounds and helpers for closed-loop routes.
class LoopRoute {
  static const double minDistanceKm = 1.0;
  static const double maxDistanceKm = 30.0;
  static const double defaultDistanceKm = 5.0;

  /// Clamps [distanceKm] to `[minDistanceKm, maxDistanceKm]`, falling back to
  /// [defaultDistanceKm] when unavailable or non-finite.
  static double clampDistanceKm(double? distanceKm) {
    if (distanceKm == null || !distanceKm.isFinite) {
      return defaultDistanceKm;
    }
    return distanceKm.clamp(minDistanceKm, maxDistanceKm).toDouble();
  }
}
