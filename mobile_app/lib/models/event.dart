import 'organization.dart';

/// Where an event comes from: created in Campus Motion or relayed from a
/// partner club's Strava announcement.
enum EventSource { campusMotion, strava }

/// Whether [url] is a Strava group event page
/// (`https://www.strava.com/clubs/<id or slug>/group_events/<id>`). The app
/// only opens such links for relayed events.
bool isStravaEventUrl(String? url) => RegExp(
  r'^https://(www\.)?strava\.com/clubs/[A-Za-z0-9_-]+/group_events/[0-9]+/?$',
).hasMatch((url ?? '').trim());

class Event {
  final int id;
  final String title;
  final String body;
  final DateTime startTime;
  final DateTime endTime;
  final double? distanceM;
  final double? durationMinutes;
  final String? sport;
  final int participantCount;
  final DateTime createdAt;
  final int? userId;
  final EventSource source;
  final OrganizationSummary? organization;

  /// Link to the event on Strava, where people sign up for relayed events.
  final String? externalUrl;
  final String? location;
  final bool isPinned;

  /// Hidden from the feed by an admin. Only admin responses carry it.
  final bool isHidden;

  Event({
    required this.id,
    required this.title,
    required this.body,
    required this.startTime,
    required this.endTime,
    this.distanceM,
    this.durationMinutes,
    this.sport,
    required this.participantCount,
    required this.createdAt,
    this.userId,
    this.source = EventSource.campusMotion,
    this.organization,
    this.externalUrl,
    this.location,
    this.isPinned = false,
    this.isHidden = false,
  });

  factory Event.fromJson(Map<String, dynamic> json) {
    final startTime = json['start_time'] != null
        ? DateTime.tryParse(json['start_time'] as String)?.toLocal() ??
              DateTime.now()
        : DateTime.now();

    final endTime = json['end_time'] != null
        ? DateTime.tryParse(json['end_time'] as String)?.toLocal() ??
              startTime.add(const Duration(hours: 1))
        : startTime.add(const Duration(hours: 1));

    return Event(
      id: json['id'] as int? ?? 0,
      title: json['title'] as String? ?? '',
      body: json['body'] as String? ?? '',
      startTime: startTime,
      endTime: endTime,
      distanceM: json['distance_m'] != null
          ? double.tryParse(json['distance_m'].toString())
          : null,
      durationMinutes: json['duration_minutes'] != null
          ? double.tryParse(json['duration_minutes'].toString())
          : (json['duration'] != null
                ? double.tryParse(json['duration'].toString())
                : null),
      sport: (json['sport'] ?? json['type']) as String?,
      participantCount: json['participant_count'] as int? ?? 0,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String)?.toLocal() ??
                DateTime.now()
          : DateTime.now(),
      userId: json['user_id'] as int?,
      source: json['source'] == 'strava'
          ? EventSource.strava
          : EventSource.campusMotion,
      organization: json['organization'] is Map<String, dynamic>
          ? OrganizationSummary.fromJson(
              json['organization'] as Map<String, dynamic>,
            )
          : null,
      externalUrl: json['strava_url'] as String?,
      location: json['location'] as String?,
      isPinned: json['is_pinned'] as bool? ?? false,
      isHidden: json['is_hidden'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'title': title,
      'body': body,
      'start_time': startTime.toUtc().toIso8601String(),
      'end_time': endTime.toUtc().toIso8601String(),
      if (distanceM != null) 'distance_m': distanceM,
      if (userId != null) 'user_id': userId,
    };
  }
}
