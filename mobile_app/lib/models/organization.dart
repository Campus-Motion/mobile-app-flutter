/// A partner club whose Strava events are relayed into Campus Motion.
/// Contract: docs/api/organizations.md.
enum OrganizationStatus {
  pending,
  active,
  paused;

  static OrganizationStatus fromJson(Object? value) =>
      OrganizationStatus.values.firstWhere(
        (s) => s.name == value,
        orElse: () => OrganizationStatus.active,
      );
}

/// Whether [url] is a Strava club page (`https://www.strava.com/clubs/<id or
/// slug>`). Proposals must use one, and the app only opens such links.
bool isStravaClubUrl(String? url) => RegExp(
  r'^https://(www\.)?strava\.com/clubs/[A-Za-z0-9_-]+/?$',
).hasMatch((url ?? '').trim());

class Organization {
  final int id;
  final String name;
  final String description;
  final String? logoUrl;
  final String? stravaClubId;
  final String? stravaUrl;
  final List<String> sportTypes;
  final String? city;
  final int followerCount;
  final bool isFollowed;
  final OrganizationStatus status;

  const Organization({
    required this.id,
    required this.name,
    this.description = '',
    this.logoUrl,
    this.stravaClubId,
    this.stravaUrl,
    this.sportTypes = const [],
    this.city,
    this.followerCount = 0,
    this.isFollowed = false,
    this.status = OrganizationStatus.active,
  });

  factory Organization.fromJson(Map<String, dynamic> json) {
    return Organization(
      id: json['id'] as int? ?? 0,
      name: json['name'] as String? ?? '',
      description: json['description'] as String? ?? '',
      logoUrl: json['logo_url'] as String?,
      stravaClubId: json['strava_club_id']?.toString(),
      stravaUrl: json['strava_url'] as String?,
      sportTypes: (json['sport_types'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toList(),
      city: json['city'] as String?,
      followerCount: json['follower_count'] as int? ?? 0,
      isFollowed: json['is_followed'] as bool? ?? false,
      status: OrganizationStatus.fromJson(json['status']),
    );
  }

  Organization copyWith({int? followerCount, bool? isFollowed}) {
    return Organization(
      id: id,
      name: name,
      description: description,
      logoUrl: logoUrl,
      stravaClubId: stravaClubId,
      stravaUrl: stravaUrl,
      sportTypes: sportTypes,
      city: city,
      followerCount: followerCount ?? this.followerCount,
      isFollowed: isFollowed ?? this.isFollowed,
      status: status,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'description': description,
      'logo_url': logoUrl,
      'strava_club_id': stravaClubId,
      'strava_url': stravaUrl,
      'sport_types': sportTypes,
      'city': city,
      'follower_count': followerCount,
      'is_followed': isFollowed,
      'status': status.name,
    };
  }
}

/// The organization shown on an event card.
class OrganizationSummary {
  final int id;
  final String name;
  final String? logoUrl;

  const OrganizationSummary({
    required this.id,
    required this.name,
    this.logoUrl,
  });

  factory OrganizationSummary.fromJson(Map<String, dynamic> json) {
    return OrganizationSummary(
      id: json['id'] as int? ?? 0,
      name: json['name'] as String? ?? '',
      logoUrl: json['logo_url'] as String?,
    );
  }
}
