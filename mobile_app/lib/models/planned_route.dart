import 'package:latlong2/latlong.dart';

/// A running loop suggested by the route planner (`POST /routes/generate`).
class PlannedRoute {
  /// Longest loop the planner accepts, in kilometres.
  static const double maxDistanceKm = 12.0;

  /// Shown instead of routes when the target distance is above the limit.
  static const String distanceLimitMessage =
      'Route suggestions currently support up to 12 km. '
      'Lower the target distance.';

  final int id;
  final double lengthKm;
  final int gainM;
  final int lossM;

  /// Mean slope difficulty from 0 (flat) to 1 (12% slope or steeper).
  final double meanDifficulty;
  final double maxGradePct;

  /// Points of the route as `[latitude, longitude]`.
  final List<List<double>> path;

  /// [path] as map coordinates.
  List<LatLng> get latLngPath => [
    for (final point in path) LatLng(point[0], point[1]),
  ];

  /// Difficulty (0 to 1) of each step: entry `i` is the step from
  /// `path[i]` to `path[i + 1]`.
  final List<double> difficulty;

  const PlannedRoute({
    required this.id,
    required this.lengthKm,
    required this.gainM,
    required this.lossM,
    required this.meanDifficulty,
    required this.maxGradePct,
    required this.path,
    required this.difficulty,
  });

  factory PlannedRoute.fromJson(Map<String, dynamic> json) {
    return PlannedRoute(
      id: (json['id'] as num).toInt(),
      lengthKm: (json['length_km'] as num).toDouble(),
      gainM: (json['gain_m'] as num?)?.toInt() ?? 0,
      lossM: (json['loss_m'] as num?)?.toInt() ?? 0,
      meanDifficulty: (json['mean_difficulty'] as num?)?.toDouble() ?? 0.0,
      maxGradePct: (json['max_grade_pct'] as num?)?.toDouble() ?? 0.0,
      path: [
        for (final point in (json['path'] as List<dynamic>? ?? const []))
          [
            ((point as List<dynamic>)[0] as num).toDouble(),
            (point[1] as num).toDouble(),
          ],
      ],
      difficulty: [
        for (final value in (json['difficulty'] as List<dynamic>? ?? const []))
          (value as num).toDouble(),
      ],
    );
  }
}
