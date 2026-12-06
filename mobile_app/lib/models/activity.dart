import 'package:mobile_app/models/activity_type.dart';

class Activity {
  final int id;
  final String title;
  final String type;
  final int userId;
  final bool isPublic;
  final DateTime createdAt;
  final DateTime? startedAt;
  final double?
  duration; // In minutes, hours, or seconds depending on frontend representation
  final double? distanceKm;
  final int? elevationGainM;
  final int? elevationLossM;
  final int? waypointCount;
  final String? source;
  final String? body;
  final bool hasFit;
  final bool isFromEvent;

  Activity({
    required this.id,
    required this.title,
    required this.type,
    required this.userId,
    required this.isPublic,
    required this.createdAt,
    this.startedAt,
    this.duration,
    this.distanceKm,
    this.elevationGainM,
    this.elevationLossM,
    this.waypointCount,
    this.source,
    this.body,
    this.hasFit = false,
    this.isFromEvent = false,
  });

  /// Activity start time when available, falling back to creation time for
  /// legacy payloads that omit `started_at`.
  DateTime get effectiveDate => startedAt ?? createdAt;

  /// Default cruising speed in km/h for a sport type, used when estimating
  /// activity distance or preview loop duration.
  static double defaultSpeedKmh(String type) =>
      ActivityType.fromKey(type).defaultSpeedKmh;

  static int? _parseOptionalInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.round();
    return int.tryParse(value.toString());
  }

  static DateTime? _parseOptionalDateTime(dynamic value) {
    if (value is! String || value.isEmpty) return null;
    return DateTime.tryParse(value)?.toLocal();
  }

  static double? _parseDistanceKm(Map<String, dynamic> json) {
    final km = json['distance_km'] != null
        ? double.tryParse(json['distance_km'].toString())
        : null;
    if (km != null) return km;
    final meters = json['distance_m'] != null
        ? double.tryParse(json['distance_m'].toString())
        : null;
    return meters != null ? meters / 1000.0 : null;
  }

  factory Activity.fromJson(Map<String, dynamic> json) {
    return Activity(
      id: json['id'] as int? ?? 0,
      title: json['title'] as String? ?? '',
      type: json['type'] as String? ?? '',
      userId: json['user_id'] as int? ?? 0,
      isPublic: json['is_public'] as bool? ?? false,
      createdAt: _parseOptionalDateTime(json['created_at']) ?? DateTime.now(),
      startedAt: _parseOptionalDateTime(json['started_at']),
      duration: json['duration'] != null
          ? double.tryParse(json['duration'].toString())
          : null,
      distanceKm: _parseDistanceKm(json),
      elevationGainM: _parseOptionalInt(json['elevation_gain_m']),
      elevationLossM: _parseOptionalInt(json['elevation_loss_m']),
      waypointCount: _parseOptionalInt(json['waypoint_count']),
      source: json['source'] as String?,
      body: json['body'] as String?,
      hasFit: json['has_fit'] as bool? ?? (json['hasFit'] as bool? ?? false),
      isFromEvent:
          json['is_from_event'] as bool? ??
          (json['isFromEvent'] as bool? ?? (json['event_id'] != null)),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'title': title,
      'type': type,
      if (body != null) 'body': body,
      if (duration != null) 'duration': duration,
      if (distanceKm != null) 'distance_km': distanceKm,
      'is_public': isPublic,
      if (hasFit) 'has_fit': hasFit,
      if (isFromEvent) 'is_from_event': isFromEvent,
    };
  }

  /// Returns whether the sport type is locked (i.e. auto-detected by FIT and not 'other').
  bool get isTypeLocked =>
      hasFit && ActivityType.fromKey(type) != ActivityType.other;

  /// Returns whether the duration is locked (i.e. auto-detected by FIT and > 0).
  bool get isDurationLocked => hasFit && (duration != null && duration! > 0);

  /// Returns whether the distance is locked (i.e. auto-detected by FIT and > 0).
  bool get isDistanceLocked =>
      hasFit && (distanceKm != null && distanceKm! > 0);
}
