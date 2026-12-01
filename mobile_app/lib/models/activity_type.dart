/// Canonical, ordered list of harmonized Campus Motion activity disciplines.
///
/// UI icons and colour tokens live in
/// `package:mobile_app/constants/activity_types.dart` so `lib/models/` and
/// `lib/services/` stay free of Flutter UI imports.
enum ActivityType {
  run(key: 'run', label: 'Run', defaultSpeedKmh: 10.0),
  cycle(key: 'cycle', label: 'Cycle', defaultSpeedKmh: 20.0),
  walk(key: 'walk', label: 'Walk', defaultSpeedKmh: 5.0),
  hike(key: 'hike', label: 'Hike', defaultSpeedKmh: 4.0),
  swim(key: 'swim', label: 'Swim', defaultSpeedKmh: 2.0),
  other(key: 'other', label: 'Other', defaultSpeedKmh: 5.0);

  final String key;
  final String label;
  final double defaultSpeedKmh;

  const ActivityType({
    required this.key,
    required this.label,
    required this.defaultSpeedKmh,
  });

  /// Canonical ordered keys matching [ActivityType.values].
  static const List<String> allKeys = [
    'run',
    'cycle',
    'walk',
    'hike',
    'swim',
    'other',
  ];

  /// Set of all canonical activity-type keys.
  static const Set<String> allKeySet = {
    'run',
    'cycle',
    'walk',
    'hike',
    'swim',
    'other',
  };

  /// Resolves any raw activity-type string to a canonical [ActivityType],
  /// falling back to [ActivityType.other] for empty or unknown values.
  static ActivityType fromKey(String? type) {
    final normalized = (type ?? '').trim().toLowerCase();
    for (final value in values) {
      if (value.key == normalized) {
        return value;
      }
    }
    return ActivityType.other;
  }

  /// Normalizes any raw activity-type string to a canonical key in [allKeySet].
  static String normalizeKey(String? type) => fromKey(type).key;

  /// Formats a default activity title such as `'Morning Run'` or
  /// `'Evening Workout'` (for [ActivityType.other]).
  String defaultTitle({DateTime? now}) {
    final hour = (now ?? DateTime.now()).hour;
    final String timeOfDay;
    if (hour < 12) {
      timeOfDay = 'Morning';
    } else if (hour < 17) {
      timeOfDay = 'Afternoon';
    } else {
      timeOfDay = 'Evening';
    }
    final sportLabel = this == ActivityType.other ? 'Workout' : label;
    return '$timeOfDay $sportLabel';
  }
}
