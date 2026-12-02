import 'dart:convert';

import 'package:mobile_app/models/activity.dart';
import 'package:mobile_app/models/loop_route.dart';
import 'package:mobile_app/models/planned_route.dart';
import 'package:mobile_app/services/api_service.dart';

/// Generates closed-loop routes around a target distance.
///
/// [generateLoop] is a local preview estimate with no network call;
/// [planRoutes] asks the Campus Motion route planner for real running loops.
class LoopRouteService {
  static final LoopRouteService _instance = LoopRouteService._internal();
  factory LoopRouteService() => _instance;
  LoopRouteService._internal();

  final ApiService _apiService = ApiService();

  /// Asks the backend route planner for up to three running loops starting
  /// inside EPFL. An empty list means no route could be found.
  Future<List<PlannedRoute>> planRoutes({
    required double distanceKm,
    required String difficulty,
  }) async {
    final response = await _apiService.post('/routes/generate', {
      'distance_km': distanceKm,
      'difficulty': difficulty,
    });
    if (response.statusCode != 200) {
      throw Exception('Failed to plan routes: ${response.statusCode}');
    }
    final data = json.decode(response.body)['data'] as List<dynamic>;
    return [
      for (final route in data)
        PlannedRoute.fromJson(route as Map<String, dynamic>),
    ];
  }

  /// Generates a preview loop for [targetDistanceKm] and [sportType].
  Future<LoopRoute> generateLoop({
    required double targetDistanceKm,
    required String sportType,
  }) async {
    final clampedDistance = LoopRoute.clampDistanceKm(targetDistanceKm);
    final speedKmh = Activity.defaultSpeedKmh(sportType);
    final durationSeconds = ((clampedDistance / speedKmh) * 3600).round();

    return LoopRoute(
      targetDistanceKm: clampedDistance,
      estimatedDistanceKm: clampedDistance,
      estimatedDuration: Duration(seconds: durationSeconds),
      sportType: sportType,
      isPreview: true,
    );
  }
}
