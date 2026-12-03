import 'dart:convert';

import 'package:mobile_app/models/planned_route.dart';
import 'package:mobile_app/services/api_service.dart';

/// Asks the Campus Motion route planner for closed-loop routes around a target
/// distance.
class LoopRouteService {
  static final LoopRouteService _instance = LoopRouteService._internal();
  factory LoopRouteService() => _instance;
  LoopRouteService._internal();

  /// Longer than the backend's own 30 s limit, so a slow planner is reported
  /// by the server first and only a silent connection ends here.
  static const Duration _planTimeout = Duration(seconds: 35);

  final ApiService _apiService = ApiService();

  /// Asks the backend route planner for up to three running loops starting
  /// inside EPFL. An empty list means no route could be found.
  Future<List<PlannedRoute>> planRoutes({
    required double distanceKm,
    required String difficulty,
  }) async {
    final response = await _apiService
        .post('/routes/generate', {
          'distance_km': distanceKm,
          'difficulty': difficulty,
        })
        .timeout(_planTimeout);
    if (response.statusCode != 200) {
      throw Exception('Failed to plan routes: ${response.statusCode}');
    }
    final data = json.decode(response.body)['data'] as List<dynamic>;
    return [
      for (final route in data)
        PlannedRoute.fromJson(route as Map<String, dynamic>),
    ];
  }
}
