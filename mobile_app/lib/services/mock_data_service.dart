import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import '../models/activity.dart';
import '../models/activity_type.dart';
import '../models/health.dart';
import '../models/waypoint.dart';
import 'activity_service.dart' show DisciplineSummary;
import 'fit_decoder.dart';
import 'mock_organization_store.dart';

/// In-memory mock data store providing realistic backend responses
/// for developer demos and offline testing when the database is unavailable.
class MockDataService {
  static final MockDataService _instance = MockDataService._internal();
  factory MockDataService() => _instance;
  MockDataService._internal() {
    _mockUsers = [..._mockFollowers, ..._mockFollowing];
  }

  /// Token returned by the mock login. Older demo sessions also stored it, so
  /// [AuthService] must not send it to the real API after a restart.
  static const String loginToken = 'mock-dev-jwt-token';

  static const Map<String, String> _jsonHeaders = {
    'content-type': 'application/json; charset=utf-8',
  };

  /// Optional request interceptor for tests (for example to return a failing
  /// HTTP response or throw a network error for a specific method and path).
  /// Return `null` to fall through to the default mock handler.
  http.Response? Function(String method, String path)? requestOverride;

  /// Answers `400` to `GET /events` with a `followed_only` query, as the live
  /// backend does until it supports that filter. For tests.
  bool rejectFollowedOnly = false;

  static const String _defaultMockRole = String.fromEnvironment(
    'MOCK_ROLE',
    defaultValue: 'student',
  );
  String _mockRole = _defaultMockRole;

  /// Role of the mock user. `--dart-define=MOCK_ROLE=admin` opens the admin
  /// tools in mock mode; tests set it directly.
  String get mockRole => _mockRole;
  set mockRole(String role) {
    _mockRole = role;
    _mockUser['role'] = role;
  }

  // Mock User
  final Map<String, dynamic> _mockUser = {
    'id': 1,
    'username': 'Robin.Doe',
    'email': 'robin.doe@epfl.ch',
    'photo_url': null,
    'role': _defaultMockRole,
    'created_at': DateTime.now()
        .subtract(const Duration(days: 30))
        .toIso8601String(),
  };

  int get currentMockUserId => _mockUser['id'] as int;

  void setMockUserProfile({required int userId}) {
    if (userId == 2) {
      _mockUser
        ..['id'] = 2
        ..['username'] = 'Camille.B'
        ..['email'] = 'camille.b@epfl.ch'
        ..['photo_url'] = null
        ..['role'] = _mockRole;
    } else {
      _mockUser
        ..['id'] = 1
        ..['username'] = 'Robin.Doe'
        ..['email'] = 'robin.doe@epfl.ch'
        ..['photo_url'] = null
        ..['role'] = _mockRole;
    }
  }

  // Mock User Preferences
  final Map<String, dynamic> _mockPreferences = {
    'user_id': 1,
    'preferred_sports': ['running', 'trail', 'cycling'],
    'intensity': 'moderate',
    'goal': 'stay_active',
    'level': 'intermediate',
    'open_to_groups': true,
    'open_to_new_sports': true,
    'max_distance_km': 15.0,
  };

  // Mock Health Record (GDPR Article 9 encrypted payload compliant)
  static Map<String, dynamic> _buildInitialHealth() {
    final consentGivenAt = DateTime.now().toUtc().subtract(
      const Duration(days: 30),
    );
    return {
      'born': '2002-04-12',
      'weight_kg': 68.5,
      'height_cm': 178.0,
      'consent_given_at': consentGivenAt.toIso8601String(),
      'retain_until': HealthData.computeRetainUntil(consentGivenAt),
    };
  }

  Map<String, dynamic>? _mockHealth = _buildInitialHealth();

  /// The health data key envelope (`/users/me/key-envelope`), opaque here.
  String? _mockKeyEnvelope;

  /// Like the backend, an encrypted record keeps no plaintext health field.
  static void _dropPlaintextHealth(Map<String, dynamic> health) {
    if ((health['client_key_version'] as int? ?? 1) <
        HealthData.encryptedKeyVersion) {
      return;
    }
    for (final field in ['born', 'weight_kg', 'height_cm', 'heart_rate_bpm']) {
      health.remove(field);
    }
  }

  Map<String, dynamic>? _lastRegistrationRequest;

  Map<String, dynamic>? get lastRegistrationRequest =>
      _lastRegistrationRequest == null
      ? null
      : Map<String, dynamic>.unmodifiable(_lastRegistrationRequest!);

  // Mock Campus News
  final List<Map<String, dynamic>> _mockNews = [
    {
      'id': 1,
      'title': 'Welcome to Campus Motion 2026!',
      'body':
          'Explore the fitness trails connecting EPFL and UNIL, participate in community sports events, and track your workouts safely with end-to-end privacy. This semester brings weekly lakeside runs, new loop suggestions tailored to your target distance, and partner club sessions right on the Events feed.\n\nWhether you are training for a half marathon or just stepping out for a brisk walk between lectures, check the Home tab each week for fresh routes and open group workouts.',
      'photo_url': null,
      'author_id': 1,
      'is_published': true,
      'published_at': DateTime.now()
          .subtract(const Duration(days: 2))
          .toIso8601String(),
      'created_at': DateTime.now()
          .subtract(const Duration(days: 2))
          .toIso8601String(),
    },
    {
      'id': 2,
      'title': 'Autumn Lake-to-Campus Trail Challenge',
      'body':
          'The annual lakefront trail challenge is now open. Complete the 5 checkpoints from Dorigny to Rolex Learning Center to claim your finisher badge.',
      'photo_url': null,
      'author_id': 1,
      'is_published': true,
      'published_at': DateTime.now()
          .subtract(const Duration(days: 5))
          .toIso8601String(),
      'created_at': DateTime.now()
          .subtract(const Duration(days: 5))
          .toIso8601String(),
    },
  ];

  // Mock Campus Events
  final List<Map<String, dynamic>> _mockEvents = [
    {
      // Started but not ended: listed under "Happening now" in the feed.
      'id': 106,
      'title': 'Lunchtime Campus Loop',
      'body':
          'An easy 4km loop around the EPFL campus. Join on the way at the Esplanade.',
      'start_time': DateTime.now()
          .subtract(const Duration(minutes: 30))
          .toIso8601String(),
      'end_time': DateTime.now()
          .add(const Duration(hours: 1))
          .toIso8601String(),
      'distance_m': 4000.0,
      'participant_count': 0,
      'created_at': DateTime.now()
          .subtract(const Duration(days: 1))
          .toIso8601String(),
    },
    {
      'id': 101,
      'title': 'Sunset Lake Trail Run',
      'body':
          'Join students for a relaxed 5km evening jog along Lake Geneva starting from Centre Sportif Dorigny.',
      'start_time': DateTime.now()
          .add(const Duration(hours: 4))
          .toIso8601String(),
      'end_time': DateTime.now()
          .add(const Duration(hours: 5))
          .toIso8601String(),
      'distance_m': 5000.0,
      'participant_count': 9,
      'created_at': DateTime.now()
          .subtract(const Duration(days: 3))
          .toIso8601String(),
    },
    {
      'id': 102,
      'title': 'Morning Campus Interval Training',
      'body':
          'Sprint intervals and mobility drill session on the athletic track. Suitable for all fitness levels.',
      'start_time': DateTime.now()
          .add(const Duration(days: 1, hours: 2))
          .toIso8601String(),
      'end_time': DateTime.now()
          .add(const Duration(days: 1, hours: 3))
          .toIso8601String(),
      'distance_m': 3500.0,
      'participant_count': 6,
      'created_at': DateTime.now()
          .subtract(const Duration(days: 2))
          .toIso8601String(),
    },
    {
      'id': 103,
      'title': 'Dorigny to Morges Group Ride',
      'body':
          'Scenic road cycling along the lakefront route. Bring your bike and helmet!',
      'start_time': DateTime.now()
          .add(const Duration(days: 3))
          .toIso8601String(),
      'end_time': DateTime.now()
          .add(const Duration(days: 3, hours: 2))
          .toIso8601String(),
      'distance_m': 22000.0,
      'participant_count': 14,
      'created_at': DateTime.now()
          .subtract(const Duration(days: 1))
          .toIso8601String(),
    },
    {
      'id': 104,
      'title': 'Past Campus Welcome Run',
      'body': 'Completed 5km campus welcome run.',
      'user_id': 1,
      'start_time': DateTime.now()
          .subtract(const Duration(days: 2))
          .toIso8601String(),
      'end_time': DateTime.now()
          .subtract(const Duration(days: 2, hours: -1))
          .toIso8601String(),
      'distance_m': 5000.0,
      'participant_count': 18,
      'created_at': DateTime.now()
          .subtract(const Duration(days: 5))
          .toIso8601String(),
    },
    {
      'id': 105,
      'title': 'Lakeside Track Recovery Session',
      'body': 'Light recovery session by the lake track.',
      'user_id': 3,
      'start_time': DateTime.now()
          .subtract(const Duration(days: 4))
          .toIso8601String(),
      'end_time': DateTime.now()
          .subtract(const Duration(days: 4, hours: -1))
          .toIso8601String(),
      'distance_m': 4000.0,
      'participant_count': 7,
      'created_at': DateTime.now()
          .subtract(const Duration(days: 6))
          .toIso8601String(),
    },
  ];

  // Mock Activities (2 instances per discipline: run, cycle, walk, hike)
  static List<Map<String, dynamic>> _buildInitialActivities() => [
    {
      'id': 201,
      'title': 'Morning Campus Run',
      'type': 'run',
      'user_id': 1,
      'is_public': true,
      'duration': 34.5,
      'distance_km': 6.2,
      'has_fit': true,
      'body':
          'Nice 6.2km loop through EPFL Innovation Park down to the lake shores.',
      'created_at': DateTime.now()
          .subtract(const Duration(days: 1))
          .toIso8601String(),
    },
    {
      'id': 202,
      'title': 'Evening Innovation Park Run',
      'type': 'run',
      'user_id': 1,
      'is_public': true,
      'duration': 28.0,
      'distance_km': 5.1,
      'has_fit': true,
      'body': 'Tempo run crossing the central campus avenue toward Dorigny.',
      'created_at': DateTime.now()
          .subtract(const Duration(days: 2))
          .toIso8601String(),
    },
    {
      'id': 203,
      'title': 'Dorigny Lakefront Cycle',
      'type': 'cycle',
      'user_id': 1,
      'is_public': true,
      'duration': 48.0,
      'distance_km': 16.0,
      'has_fit': true,
      'body': 'Recovery ride between classes along the lakeside bike path.',
      'created_at': DateTime.now()
          .subtract(const Duration(days: 3))
          .toIso8601String(),
    },
    {
      'id': 204,
      'title': 'St-Sulpice Campus Ride',
      'type': 'cycle',
      'user_id': 1,
      'is_public': true,
      'duration': 42.0,
      'distance_km': 14.2,
      'has_fit': true,
      'body': 'Afternoon ride from campus sharing the lakeside section.',
      'created_at': DateTime.now()
          .subtract(const Duration(days: 4))
          .toIso8601String(),
    },
    {
      'id': 205,
      'title': 'Campus Trail Walk',
      'type': 'walk',
      'user_id': 1,
      'is_public': false,
      'duration': 25.0,
      'distance_km': 2.1,
      'has_fit': true,
      'body': 'Walking the fitness checkpoints around Rolex Learning Center.',
      'created_at': DateTime.now()
          .subtract(const Duration(days: 5))
          .toIso8601String(),
    },
    {
      'id': 206,
      'title': 'Lakeside Walk',
      'type': 'walk',
      'user_id': 1,
      'is_public': true,
      'duration': 30.0,
      'distance_km': 2.5,
      'has_fit': true,
      'body': 'Gentle stroll along Lake Geneva crossing the esplanade.',
      'created_at': DateTime.now()
          .subtract(const Duration(days: 6))
          .toIso8601String(),
    },
    {
      'id': 207,
      'title': 'Campus Hill Hike',
      'type': 'hike',
      'user_id': 1,
      'is_public': true,
      'duration': 75.0,
      'distance_km': 6.8,
      'has_fit': true,
      'body': 'Scenic hike towards Mount Dorigny view.',
      'created_at': DateTime.now()
          .subtract(const Duration(days: 7))
          .toIso8601String(),
    },
    {
      'id': 208,
      'title': 'Chamberonne Forest Hike',
      'type': 'hike',
      'user_id': 1,
      'is_public': true,
      'duration': 65.0,
      'distance_km': 5.9,
      'has_fit': true,
      'body': 'Forest loop crossing the northern hill ridge.',
      'created_at': DateTime.now()
          .subtract(const Duration(days: 8))
          .toIso8601String(),
    },
  ];

  late final List<Map<String, dynamic>> _mockActivities =
      _buildInitialActivities();
  int _lastAllocatedActivityId = 208;

  int _allocateActivityId() {
    int maxId = _lastAllocatedActivityId;
    for (final activity in _mockActivities) {
      final id = activity['id'] as int? ?? 0;
      if (id > maxId) maxId = id;
    }
    for (final id in _mockWaypoints.keys) {
      if (id > maxId) maxId = id;
    }
    _lastAllocatedActivityId = maxId + 1;
    return _lastAllocatedActivityId;
  }

  // Default fallback Mock Waypoints (Run 1)
  final List<Map<String, dynamic>> _defaultMockWaypoints = [
    {
      'id': 1,
      'sequence_order': 0,
      'latitude': 46.5190,
      'longitude': 6.5660,
      'altitude_m': 395.0,
      'recorded_at': '2026-11-16T08:00:00Z',
    },
    {
      'id': 2,
      'sequence_order': 1,
      'latitude': 46.5205,
      'longitude': 6.5680,
      'altitude_m': 393.5,
      'recorded_at': '2026-11-16T08:00:55Z',
    },
    {
      'id': 3,
      'sequence_order': 2,
      'latitude': 46.5218,
      'longitude': 6.5725,
      'altitude_m': 388.0,
      'recorded_at': '2026-11-16T08:02:35Z',
    },
    {
      'id': 4,
      'sequence_order': 3,
      'latitude': 46.5195,
      'longitude': 6.5760,
      'altitude_m': 385.0,
      'recorded_at': '2026-11-16T08:04:30Z',
    },
    {
      'id': 5,
      'sequence_order': 4,
      'latitude': 46.5170,
      'longitude': 6.5720,
      'altitude_m': 390.0,
      'recorded_at': '2026-11-16T08:07:00Z',
    },
    {
      'id': 6,
      'sequence_order': 5,
      'latitude': 46.5160,
      'longitude': 6.5665,
      'altitude_m': 398.0,
      'recorded_at': '2026-11-16T08:10:00Z',
    },
    {
      'id': 7,
      'sequence_order': 6,
      'latitude': 46.5190,
      'longitude': 6.5660,
      'altitude_m': 395.0,
      'recorded_at': '2026-11-16T08:11:35Z',
    },
  ];

  Map<int, List<Map<String, dynamic>>> _buildInitialWaypoints() => {
    // Run 1 & Run 2: share the Innovation Park segment (46.5205,6.5680 -> 46.5218,6.5725 -> 46.5195,6.5760)
    201: List<Map<String, dynamic>>.from(_defaultMockWaypoints),
    202: [
      {
        'id': 21,
        'sequence_order': 0,
        'latitude': 46.5242,
        'longitude': 6.5655,
        'altitude_m': 405.0,
        'recorded_at': '2026-11-15T17:00:00Z',
      },
      {
        'id': 22,
        'sequence_order': 1,
        'latitude': 46.5205,
        'longitude': 6.5680,
        'altitude_m': 393.5,
        'recorded_at': '2026-11-15T17:02:00Z',
      },
      {
        'id': 23,
        'sequence_order': 2,
        'latitude': 46.5218,
        'longitude': 6.5725,
        'altitude_m': 388.0,
        'recorded_at': '2026-11-15T17:03:45Z',
      },
      {
        'id': 24,
        'sequence_order': 3,
        'latitude': 46.5195,
        'longitude': 6.5760,
        'altitude_m': 385.0,
        'recorded_at': '2026-11-15T17:05:30Z',
      },
      {
        'id': 25,
        'sequence_order': 4,
        'latitude': 46.5230,
        'longitude': 6.5795,
        'altitude_m': 396.0,
        'recorded_at': '2026-11-15T17:07:40Z',
      },
      {
        'id': 26,
        'sequence_order': 5,
        'latitude': 46.5252,
        'longitude': 6.5740,
        'altitude_m': 408.0,
        'recorded_at': '2026-11-15T17:09:30Z',
      },
    ],
    // Cycle 1 & Cycle 2: share the lakeside bike path (46.5152,6.5770 -> 46.5145,6.5650 -> 46.5135,6.5530)
    203: [
      {
        'id': 31,
        'sequence_order': 0,
        'latitude': 46.5148,
        'longitude': 6.5880,
        'altitude_m': 374.0,
        'recorded_at': '2026-11-14T14:00:00Z',
      },
      {
        'id': 32,
        'sequence_order': 1,
        'latitude': 46.5152,
        'longitude': 6.5770,
        'altitude_m': 375.0,
        'recorded_at': '2026-11-14T14:01:45Z',
      },
      {
        'id': 33,
        'sequence_order': 2,
        'latitude': 46.5145,
        'longitude': 6.5650,
        'altitude_m': 374.0,
        'recorded_at': '2026-11-14T14:03:20Z',
      },
      {
        'id': 34,
        'sequence_order': 3,
        'latitude': 46.5135,
        'longitude': 6.5530,
        'altitude_m': 373.5,
        'recorded_at': '2026-11-14T14:05:10Z',
      },
      {
        'id': 35,
        'sequence_order': 4,
        'latitude': 46.5120,
        'longitude': 6.5410,
        'altitude_m': 373.0,
        'recorded_at': '2026-11-14T14:07:15Z',
      },
    ],
    204: [
      {
        'id': 41,
        'sequence_order': 0,
        'latitude': 46.5215,
        'longitude': 6.5780,
        'altitude_m': 392.0,
        'recorded_at': '2026-11-13T16:00:00Z',
      },
      {
        'id': 42,
        'sequence_order': 1,
        'latitude': 46.5152,
        'longitude': 6.5770,
        'altitude_m': 375.0,
        'recorded_at': '2026-11-13T16:01:30Z',
      },
      {
        'id': 43,
        'sequence_order': 2,
        'latitude': 46.5145,
        'longitude': 6.5650,
        'altitude_m': 374.0,
        'recorded_at': '2026-11-13T16:03:10Z',
      },
      {
        'id': 44,
        'sequence_order': 3,
        'latitude': 46.5135,
        'longitude': 6.5530,
        'altitude_m': 373.5,
        'recorded_at': '2026-11-13T16:05:00Z',
      },
      {
        'id': 45,
        'sequence_order': 4,
        'latitude': 46.5205,
        'longitude': 6.5510,
        'altitude_m': 389.0,
        'recorded_at': '2026-11-13T16:07:10Z',
      },
    ],
    // Walk 1 & Walk 2: share the central esplanade walkway (46.5192,6.5675 -> 46.5202,6.5715 -> 46.5212,6.5755)
    205: [
      {
        'id': 51,
        'sequence_order': 0,
        'latitude': 46.5175,
        'longitude': 6.5640,
        'altitude_m': 392.0,
        'recorded_at': '2026-11-12T12:00:00Z',
      },
      {
        'id': 52,
        'sequence_order': 1,
        'latitude': 46.5192,
        'longitude': 6.5675,
        'altitude_m': 395.0,
        'recorded_at': '2026-11-12T12:04:00Z',
      },
      {
        'id': 53,
        'sequence_order': 2,
        'latitude': 46.5202,
        'longitude': 6.5715,
        'altitude_m': 391.0,
        'recorded_at': '2026-11-12T12:08:30Z',
      },
      {
        'id': 54,
        'sequence_order': 3,
        'latitude': 46.5212,
        'longitude': 6.5755,
        'altitude_m': 388.0,
        'recorded_at': '2026-11-12T12:13:30Z',
      },
      {
        'id': 55,
        'sequence_order': 4,
        'latitude': 46.5228,
        'longitude': 6.5785,
        'altitude_m': 390.0,
        'recorded_at': '2026-11-12T12:18:00Z',
      },
    ],
    206: [
      {
        'id': 61,
        'sequence_order': 0,
        'latitude': 46.5225,
        'longitude': 6.5655,
        'altitude_m': 399.0,
        'recorded_at': '2026-11-11T12:30:00Z',
      },
      {
        'id': 62,
        'sequence_order': 1,
        'latitude': 46.5192,
        'longitude': 6.5675,
        'altitude_m': 395.0,
        'recorded_at': '2026-11-11T12:35:00Z',
      },
      {
        'id': 63,
        'sequence_order': 2,
        'latitude': 46.5202,
        'longitude': 6.5715,
        'altitude_m': 391.0,
        'recorded_at': '2026-11-11T12:39:40Z',
      },
      {
        'id': 64,
        'sequence_order': 3,
        'latitude': 46.5212,
        'longitude': 6.5755,
        'altitude_m': 388.0,
        'recorded_at': '2026-11-11T12:44:30Z',
      },
      {
        'id': 65,
        'sequence_order': 4,
        'latitude': 46.5170,
        'longitude': 6.5765,
        'altitude_m': 381.0,
        'recorded_at': '2026-11-11T12:50:30Z',
      },
    ],
    // Hike 1 & Hike 2: share the northern hill ridge (46.5280,6.5630 -> 46.5305,6.5685)
    207: [
      {
        'id': 71,
        'sequence_order': 0,
        'latitude': 46.5255,
        'longitude': 6.5580,
        'altitude_m': 410.0,
        'recorded_at': '2026-11-10T09:00:00Z',
      },
      {
        'id': 72,
        'sequence_order': 1,
        'latitude': 46.5280,
        'longitude': 6.5630,
        'altitude_m': 428.0,
        'recorded_at': '2026-11-10T09:06:30Z',
      },
      {
        'id': 73,
        'sequence_order': 2,
        'latitude': 46.5305,
        'longitude': 6.5685,
        'altitude_m': 445.0,
        'recorded_at': '2026-11-10T09:13:30Z',
      },
      {
        'id': 74,
        'sequence_order': 3,
        'latitude': 46.5335,
        'longitude': 6.5745,
        'altitude_m': 462.0,
        'recorded_at': '2026-11-10T09:21:30Z',
      },
      {
        'id': 75,
        'sequence_order': 4,
        'latitude': 46.5360,
        'longitude': 6.5790,
        'altitude_m': 478.0,
        'recorded_at': '2026-11-10T09:28:00Z',
      },
    ],
    208: [
      {
        'id': 81,
        'sequence_order': 0,
        'latitude': 46.5250,
        'longitude': 6.5720,
        'altitude_m': 412.0,
        'recorded_at': '2026-11-09T10:00:00Z',
      },
      {
        'id': 82,
        'sequence_order': 1,
        'latitude': 46.5280,
        'longitude': 6.5630,
        'altitude_m': 428.0,
        'recorded_at': '2026-11-09T10:09:30Z',
      },
      {
        'id': 83,
        'sequence_order': 2,
        'latitude': 46.5305,
        'longitude': 6.5685,
        'altitude_m': 445.0,
        'recorded_at': '2026-11-09T10:16:30Z',
      },
      {
        'id': 84,
        'sequence_order': 3,
        'latitude': 46.5350,
        'longitude': 6.5620,
        'altitude_m': 468.0,
        'recorded_at': '2026-11-09T10:25:30Z',
      },
    ],
  };

  late final Map<int, List<Map<String, dynamic>>> _mockWaypoints =
      _buildInitialWaypoints();

  final Map<int, List<Map<String, dynamic>>> _mockEventWaypoints = {};

  late final MockOrganizationStore _organizations = MockOrganizationStore(
    currentUser: () => _mockUser,
    findUser: (id) => id == _mockUser['id']
        ? _mockUser
        : _mockFollowers
              .followedBy(_mockFollowing)
              .where((u) => u['id'] == id)
              .firstOrNull,
  );

  // Mock Followers & Following
  static List<Map<String, dynamic>> _buildInitialFollowers() => [
    {
      'id': 2,
      'username': 'Camille.B',
      'email': 'camille.b@epfl.ch',
      'role': 'student',
      'created_at': DateTime.now()
          .subtract(const Duration(days: 20))
          .toIso8601String(),
    },
    {
      'id': 3,
      'username': 'Marc.V',
      'email': 'marc.v@unil.ch',
      'role': 'student',
      'created_at': DateTime.now()
          .subtract(const Duration(days: 18))
          .toIso8601String(),
    },
  ];

  static List<Map<String, dynamic>> _buildInitialFollowing() => [
    {
      'id': 4,
      'username': 'Sarah.L',
      'email': 'sarah.l@epfl.ch',
      'role': 'student',
      'created_at': DateTime.now()
          .subtract(const Duration(days: 15))
          .toIso8601String(),
    },
  ];

  late final List<Map<String, dynamic>> _mockFollowers =
      _buildInitialFollowers();

  late final List<Map<String, dynamic>> _mockFollowing =
      _buildInitialFollowing();

  // Initialized eagerly in the constructor so unfollowing a member before the
  // first GET /users/{id} call does not erase them from the directory.
  late final List<Map<String, dynamic>> _mockUsers;

  final Map<int, List<Map<String, dynamic>>> _mockEventParticipants = {
    101: [
      {
        'id': 1,
        'username': 'Robin.Doe',
        'email': 'robin.doe@epfl.ch',
        'role': 'student',
        'created_at': DateTime.now()
            .subtract(const Duration(days: 30))
            .toIso8601String(),
        'joined_at': DateTime.now()
            .subtract(const Duration(days: 2))
            .toUtc()
            .toIso8601String(),
      },
      {
        'id': 2,
        'username': 'Camille.B',
        'email': 'camille.b@epfl.ch',
        'role': 'student',
        'created_at': DateTime.now()
            .subtract(const Duration(days: 20))
            .toIso8601String(),
        'joined_at': DateTime.now()
            .subtract(const Duration(days: 1))
            .toUtc()
            .toIso8601String(),
      },
    ],
    102: [
      {
        'id': 2,
        'username': 'Camille.B',
        'email': 'camille.b@epfl.ch',
        'role': 'student',
        'created_at': DateTime.now()
            .subtract(const Duration(days: 20))
            .toIso8601String(),
        'joined_at': DateTime.now()
            .subtract(const Duration(days: 1))
            .toUtc()
            .toIso8601String(),
      },
    ],
    103: [
      {
        'id': 3,
        'username': 'Marc.V',
        'email': 'marc.v@unil.ch',
        'role': 'student',
        'created_at': DateTime.now()
            .subtract(const Duration(days: 18))
            .toIso8601String(),
        'joined_at': DateTime.now()
            .subtract(const Duration(hours: 12))
            .toUtc()
            .toIso8601String(),
      },
    ],
    104: [
      {
        'id': 1,
        'username': 'Robin.Doe',
        'email': 'robin.doe@epfl.ch',
        'role': 'student',
        'created_at': DateTime.now()
            .subtract(const Duration(days: 30))
            .toIso8601String(),
        'joined_at': DateTime.now()
            .subtract(const Duration(days: 4))
            .toUtc()
            .toIso8601String(),
      },
      {
        'id': 2,
        'username': 'Camille.B',
        'email': 'camille.b@epfl.ch',
        'role': 'student',
        'created_at': DateTime.now()
            .subtract(const Duration(days: 20))
            .toIso8601String(),
        'joined_at': DateTime.now()
            .subtract(const Duration(days: 3))
            .toUtc()
            .toIso8601String(),
      },
    ],
    105: [
      {
        'id': 3,
        'username': 'Marc.V',
        'email': 'marc.v@unil.ch',
        'role': 'student',
        'created_at': DateTime.now()
            .subtract(const Duration(days: 18))
            .toIso8601String(),
        'joined_at': DateTime.now()
            .subtract(const Duration(days: 5))
            .toUtc()
            .toIso8601String(),
      },
    ],
  };

  /// Handles GET requests
  http.Response handleGet(String path, {Map<String, String>? headers}) {
    final uri = Uri.parse(path.startsWith('/') ? path : '/$path');
    final cleanPath = uri.path;
    final override = requestOverride?.call('GET', cleanPath);
    if (override != null) return override;
    if (rejectFollowedOnly &&
        cleanPath == '/events' &&
        uri.queryParameters.containsKey('followed_only')) {
      return http.Response(
        json.encode({'message': 'property followed_only should not exist'}),
        400,
      );
    }
    final organizationResponse = _organizations.handle('GET', uri, const {});
    if (organizationResponse != null) return organizationResponse;

    if (cleanPath == '/activities/export') {
      return http.Response(
        json.encode([
          for (final activity in _mockActivities)
            if (activity['user_id'] == _mockUser['id'])
              {...activity, 'waypoints': <dynamic>[]},
        ]),
        200,
        headers: _jsonHeaders,
      );
    }

    if (cleanPath == '/activities/heatmap') {
      // Synthetic route rendered locally; no personal GPS data or network tiles.
      return http.Response(
        json.encode({
          'image':
              'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAEAAAAAoCAYAAABOzvzpAAAHv0lEQVR4nO1ZS6wcVxE9'
              'VffT83kfO5EiWYqUxFjEmAVC2QCLBCkS8gayISxAEUhI3sRRYrFkwYY9LxgWBCE+EopEEOwQQnxXWSXLYAdDEstSgB'
              'B/3kz3dPe9VcXi9rz37ERBz++9bJgj9fTMqKfr1umqU1V3gBVWWGGFFVZY4f8VdJQ3P3fixGTqnC1iXK+inoUZG0DO'
              'OQCAmu3YZyKDCAQAEUnX82/HfT+rReiFt99ujmqNh0rAM6dOVRK6U5H85xzhNIEeY8CYqAJwPwFEoL1W99o3WHkxwA'
              'BcU7NOATLYn7PoJc32u4tXrr52mGs+FAK++sADo2MTesIxP+0Jpz3xvYFIPHNmIjiGsZFQcb8YvdPy4LUBMDMomRMF'
              'iRmyqk+mLiveUbNfidgfty6/8cvDWPuBCbhw5iOn2Ox7wdNnK3YITLki1sAMzwRHBB4OB4D4TuOE4eEDAEwBAaBmkO'
              'HIakiq6E25Ex31Kk1S+3Hq3bcvXrnyzkHWfyACnvvYg18KTBcr5zcnjtPIOYvMqJgRHcEzwRPBMYFRzssUuD0LBgKG'
              'FBA16HDOZkhq6MXQqaITQatKC9G1VvT3Ocv55y+/eflDJ+CZhx/64tjzD8eeq6nzeewcJt6h8oyKCZVjeB/gQgQHD/'
              'Ye5BzADkSuWKbBvJXnbyqAKkwyNGdoypC+Q5KMThStKNqsWIigFkWT02gh9uYsuc+88Prr//nQCPj6mfvvOU7VyxPv'
              'Hlh3rp94j2l0mDjG2HnE0Rh+OoEbT+BGI/gYQT6CnAN5BhEX599DgAKi0JxhuUfuOkjbQhY10rxG37dosqIRQd0L5i'
              'KY51QtRP7w7ly//NO33rq5X1/83RCwifh8ZHpozNyOvcNaKM6vVRFhfRNhYxNxbR1+MgGPJnAxgmIoUcAeYAbRHdxb'
              'iQBTgeYE6xOk7yCLBrmu4SYzuNlNuO3twpuipIn5ThRn753yUwAu7teXfUfA+Y8/+Ikx+E9rwccNH3QjeKxHh7Uqoj'
              'p2HPH4vag2jyFMN+DWJvDjCVxVgUMAD1EAYmCpB1jWPxvCvxCgqUdu20LAvEbavoV2+wbS9XfRbt/CrEvYToJ5ytjO'
              '2ddJrnQ9Pb5fUdx3BHjDo97RWmTXRmZUnjFyjDhdQ9g8VpzfPI64sYmwNoUblTTgGEE+lDRgVyJgTwqYWYmAJQFdB9'
              '91yE0NDgFgLkKZBdonjGSO3gy9MAJzZpaH4fMZAH85UgIYdNYxWSBCYEIgIIQAHk8RJ2vw03WE9XWE9TWE6TrcZAI3'
              'GoMHMSTnwewGDdhzYzOoKExSEb+qg7SLgSzARKG5h7YN8niCsGjgCXA7lQbw4E8eOQEAGaPU9Z0S5wI4xuJkVcHHCF'
              'eNwaMKrhrDjSpwqOB8AHkHYgZoVwfMSgvEojDxEJeW1REQgaYRXDUCxwoulmhi5+CIdg4GwcgeB7B1pAQwAL7j4YGo'
              'OMPDt0vndtSeAR4OoiKCzLu/NYOpgdhgWq6hnWt339OgHeX+vNtVLpcB0/36s28CDEZiVjo1ADqot2aB5ZLDkhM0Z3'
              'BK0JBBKRVnDGB1INXizN77DiIokgcRHM59LqGfh885lzRRgVrpGM3KBKHAjSMnQEH/1CUBqsjGkJSgXQNpG8iihlQR'
              '2YfBaQNUoCmBfVdE0Ln39gEGmOwVwRYyiGCqG0hTQxcNcttA2xYigoyhVTaDKghqLx45AWb2YlY81ZlhpKVN7XKGr2'
              't01awoPXERtZyhfQfXtuAQQLH0Ae+rAaYwVZhmWJ8hfQ/tWqSmQZ7PkLZvoZ9tI81myE2DTgQpF/vJlMVsRqT7ngv2'
              'TcCM0qtO46Ve9aOtah+SwBPBNw2IrhftUoGmHrJYIDVjuKVA7pTBIY+XpBYWCgHLCOj7oRFaINdzpNk2uls3kG7eRN'
              'O3WIhiIYpWFb1oFMOvty5dffXICfjRa9euXzh98ludyE8CgQORcRKAAKvn0CyQdoE8r0s7XI3BVSwRwMt5YCmSexkY'
              'UkCHUtgnSNdBugVyXSPNZ0jzORZdi0YUTRK0ImhFfK9W52zf3a8vwAGGoQtnTv5s5PgrU+/r6TAITYamaOQdQhzBjS'
              'q4WIFjVdpg7wHHYHq/VrjkM6SIaYmCDtK1kLZF33dY5PLEmyRosqDO2dUi1Il8beuvb/7ibvy4q1kAAHLP57soGwCe'
              'UGgtZprVoXeGVhQxZfhFg+AYjhjs/G3l7H1Ggd00UIVKhqgiqZRxWA1tNnQqaLOgFvEL0a7L9v2tS3fnPHDA/YBnTp'
              '3a8FG+GYjPjTxPRsx9ZGcVEzwzIhMcMxwtewe6bQq+fT+sQJd7AlbeJ9XdDRFVtKrcivpO9GYy/cbWa2/8/CA+HMqW'
              '2LMPP/gF7/g5z/ypwIiRXR+Y1BOpo0IAgYbul/7HlpiVyjmQUEqtuqRGvWrIateT6qua5emtv139x0HXfmibouceeS'
              'TE+sbnA9ujjuisZ9ok0H2OyJgAB0pLAj4ISwIEFtQAMSM1+5eo3hKj35DZD+bTe9544ZVX0mGs+0i2xc+dODEZbY5P'
              'EuunHZGx8jGFPEml/aP3KuCwGBumAjNhuJeU9aaYkSm/7Ob9379z7drisNd6pP8L7MWTgPv30t5j+MCZ7T7AXip7oy'
              'ussMIKK6ywwtHhv+Zgokqqx1XgAAAAAElFTkSuQmCC',
          'bounds': [
            [46.49981135346308, 6.49975927950072],
            [46.5001886458824, 6.500646691911085],
          ],
          'runs': 1,
          'points': 5,
          'pixel_m': 0.5,
          'saturation': 1.0,
        }),
        200,
        headers: _jsonHeaders,
      );
    }

    if (cleanPath == '/users/me') {
      final authHeader = headers?['Authorization'];
      if (authHeader != null &&
          (authHeader == 'Bearer expired' ||
              authHeader == 'Bearer rejected' ||
              authHeader == 'Bearer invalid')) {
        return http.Response(
          json.encode({'message': 'Invalid or expired token'}),
          401,
          headers: _jsonHeaders,
        );
      }
      return http.Response(json.encode(_mockUser), 200, headers: _jsonHeaders);
    }

    if (cleanPath == '/users/me/preferences') {
      return http.Response(
        json.encode(_mockPreferences),
        200,
        headers: _jsonHeaders,
      );
    }

    if (cleanPath == '/users/me/key-envelope') {
      if (_mockKeyEnvelope == null) {
        return http.Response(
          json.encode({'message': 'No key envelope stored'}),
          404,
          headers: _jsonHeaders,
        );
      }
      return http.Response(
        json.encode({'key_envelope': _mockKeyEnvelope}),
        200,
        headers: _jsonHeaders,
      );
    }

    if (cleanPath == '/users/me/events') {
      return _handleGetMyEvents(uri);
    }

    if (cleanPath == '/users/me/activities') {
      return _handleGetMyActivities(uri);
    }

    if (cleanPath == '/users/me/activities/stats') {
      return _handleGetMyActivityStats(uri);
    }

    if (cleanPath == '/health') {
      if (_mockHealth == null) {
        return http.Response(
          json.encode({'message': 'No health data found'}),
          404,
          headers: _jsonHeaders,
        );
      }
      return http.Response(
        json.encode(_mockHealth),
        200,
        headers: _jsonHeaders,
      );
    }

    if (cleanPath == '/news') {
      return http.Response(
        json.encode({'data': _mockNews}),
        200,
        headers: _jsonHeaders,
      );
    }

    if (cleanPath == '/events') {
      var events = _organizations.filterEvents([
        ..._mockEvents,
        ..._organizations.visibleEvents(),
      ], uri.queryParameters);
      final afterParam = uri.queryParameters['after'];
      if (afterParam != null) {
        final afterDate = DateTime.tryParse(afterParam);
        if (afterDate != null) {
          events = events.where((e) {
            final start = DateTime.tryParse(e['start_time'] as String? ?? '');
            return start != null && start.isAfter(afterDate);
          }).toList();
        }
      }
      final beforeDate = DateTime.tryParse(uri.queryParameters['before'] ?? '');
      if (beforeDate != null) {
        events = events.where((e) {
          final start = DateTime.tryParse(e['start_time'] as String? ?? '');
          return start != null && start.isBefore(beforeDate);
        }).toList();
      }
      events.sort((a, b) {
        final aPinned = a['is_pinned'] == true;
        final bPinned = b['is_pinned'] == true;
        if (aPinned != bPinned) return aPinned ? -1 : 1;
        final aStart = DateTime.tryParse(a['start_time'] as String? ?? '');
        final bStart = DateTime.tryParse(b['start_time'] as String? ?? '');
        if (aStart != null && bStart != null) {
          final cmp = aStart.compareTo(bStart);
          if (cmp != 0) return cmp;
        } else if (aStart == null && bStart != null) {
          return 1;
        } else if (aStart != null && bStart == null) {
          return -1;
        }
        return (a['id'] as int? ?? 0).compareTo(b['id'] as int? ?? 0);
      });
      final offset = int.tryParse(uri.queryParameters['offset'] ?? '') ?? 0;
      if (offset > 0) {
        events = offset >= events.length ? [] : events.sublist(offset);
      }
      final limitParam = uri.queryParameters['limit'];
      if (limitParam != null) {
        final limit = int.tryParse(limitParam);
        if (limit != null && limit >= 0 && events.length > limit) {
          events = events.sublist(0, limit);
        }
      }
      return http.Response(
        json.encode({'data': events}),
        200,
        headers: _jsonHeaders,
      );
    }

    final eventParticipantsMatch = RegExp(
      r'^/events/(\d+)/participants$',
    ).firstMatch(cleanPath);
    if (eventParticipantsMatch != null) {
      final eventId = int.parse(eventParticipantsMatch.group(1)!);
      final participants = _mockEventParticipants[eventId] ?? [];
      return http.Response(
        json.encode({'data': participants}),
        200,
        headers: _jsonHeaders,
      );
    }

    final singleEventMatch = RegExp(r'^/events/(\d+)$').firstMatch(cleanPath);
    if (singleEventMatch != null) {
      final eventId = int.parse(singleEventMatch.group(1)!);
      final index = _mockEvents.indexWhere((e) => e['id'] == eventId);
      if (index != -1) {
        return http.Response(
          json.encode(_mockEvents[index]),
          200,
          headers: _jsonHeaders,
        );
      }
      final relayed = _organizations.visibleEvent(eventId);
      if (relayed != null) {
        return http.Response(json.encode(relayed), 200, headers: _jsonHeaders);
      }
      return http.Response(
        json.encode({'message': 'Event not found'}),
        404,
        headers: _jsonHeaders,
      );
    }

    if (cleanPath == '/activities') {
      var activities = List<Map<String, dynamic>>.from(_mockActivities);
      final typeParam = uri.queryParameters['type'];
      if (typeParam != null && typeParam.trim().isNotEmpty) {
        final targetType = typeParam.toLowerCase().trim();
        activities = activities
            .where(
              (a) =>
                  (a['type'] as String? ?? '').toLowerCase().trim() ==
                  targetType,
            )
            .toList();
      }
      final publicParam = uri.queryParameters['public'];
      if (publicParam != null) {
        final isPublic = publicParam.toLowerCase() == 'true';
        activities = activities
            .where((a) => (a['is_public'] as bool? ?? false) == isPublic)
            .toList();
      } else {
        final currentUserId = _mockUser['id'];
        activities = activities
            .where((a) => a['user_id'] == currentUserId)
            .toList();
      }
      final limitParam = uri.queryParameters['limit'];
      if (limitParam != null) {
        final limit = int.tryParse(limitParam);
        if (limit != null && activities.length > limit) {
          activities = activities.sublist(0, limit);
        }
      }
      return http.Response(
        json.encode({'data': activities}),
        200,
        headers: _jsonHeaders,
      );
    }

    final singleActivityMatch = RegExp(
      r'^/activities/(\d+)$',
    ).firstMatch(cleanPath);
    if (singleActivityMatch != null) {
      final activityId = int.parse(singleActivityMatch.group(1)!);
      final activity = _mockActivities.firstWhere(
        (a) => a['id'] == activityId,
        orElse: () => _mockActivities.first,
      );
      return http.Response(json.encode(activity), 200, headers: _jsonHeaders);
    }

    final waypointsMatch = RegExp(
      r'^/activities/(\d+)/waypoints$',
    ).firstMatch(cleanPath);
    if (waypointsMatch != null) {
      final activityId = int.parse(waypointsMatch.group(1)!);
      final waypoints = _mockWaypoints[activityId] ?? [];
      return http.Response(json.encode(waypoints), 200, headers: _jsonHeaders);
    }

    final eventWaypointsMatch = RegExp(
      r'^/events/(\d+)/waypoints$',
    ).firstMatch(cleanPath);
    if (eventWaypointsMatch != null) {
      final eventId = int.parse(eventWaypointsMatch.group(1)!);
      final waypoints = _mockEventWaypoints[eventId] ?? [];
      return http.Response(json.encode(waypoints), 200, headers: _jsonHeaders);
    }

    if (cleanPath == '/users/search') {
      final query = (uri.queryParameters['q'] ?? '').trim().toLowerCase();
      if (query.length < 2) {
        return http.Response(
          json.encode({'message': 'q must be at least 2 characters'}),
          400,
          headers: _jsonHeaders,
        );
      }
      final matches = <int, Map<String, dynamic>>{};
      for (final user in _mockFollowers.followedBy(_mockFollowing)) {
        final username = (user['username'] as String).toLowerCase();
        if (user['id'] != _mockUser['id'] && username.startsWith(query)) {
          // Public fields only, like the real endpoint: no email.
          matches[user['id'] as int] = Map.of(user)..remove('email');
        }
      }
      final data = matches.values.take(20).toList();
      return http.Response(
        json.encode({
          'data': data,
          'meta': {'total': data.length, 'limit': 20},
        }),
        200,
        headers: _jsonHeaders,
      );
    }

    final followersMatch = RegExp(
      r'^/users/(\d+)/followers$',
    ).firstMatch(cleanPath);
    if (followersMatch != null) {
      return _handleGetFollowList(_mockFollowers, uri);
    }

    final followingMatch = RegExp(
      r'^/users/(\d+)/following$',
    ).firstMatch(cleanPath);
    if (followingMatch != null) {
      return _handleGetFollowList(_mockFollowing, uri);
    }

    final singleUserMatch = RegExp(r'^/users/(\d+)$').firstMatch(cleanPath);
    if (singleUserMatch != null) {
      final userId = int.parse(singleUserMatch.group(1)!);
      final match = [
        _mockUser,
        ..._mockUsers,
      ].where((u) => u['id'] == userId).firstOrNull;
      if (match == null) {
        return http.Response(
          json.encode({'message': 'User not found'}),
          404,
          headers: _jsonHeaders,
        );
      }
      return http.Response(
        json.encode(Map.of(match)..remove('email')),
        200,
        headers: _jsonHeaders,
      );
    }

    return http.Response(json.encode({'data': []}), 200, headers: _jsonHeaders);
  }

  /// Handles POST requests
  http.Response handlePost(String path, dynamic body) {
    final uri = Uri.parse(path.startsWith('/') ? path : '/$path');
    final cleanPath = uri.path;
    final override = requestOverride?.call('POST', cleanPath);
    if (override != null) return override;
    final organizationResponse = _organizations.handle(
      'POST',
      uri,
      _bodyMap(body),
    );
    if (organizationResponse != null) return organizationResponse;

    if (cleanPath == '/auth/login') {
      return http.Response(
        json.encode({'access_token': loginToken}),
        200,
        headers: _jsonHeaders,
      );
    }

    // Like the backend, POST stores only the first envelope.
    if (cleanPath == '/users/me/key-envelope') {
      if (_mockKeyEnvelope != null) {
        return http.Response(
          json.encode({'message': 'A key envelope is already stored'}),
          409,
          headers: _jsonHeaders,
        );
      }
      _mockKeyEnvelope = _bodyMap(body)['key_envelope'] as String?;
      return http.Response(
        json.encode({'key_envelope': _mockKeyEnvelope}),
        201,
        headers: _jsonHeaders,
      );
    }

    if (cleanPath == '/auth/register') {
      Map<String, dynamic> data = {};
      if (body is Map<String, dynamic>) {
        data = Map<String, dynamic>.from(body);
      } else if (body is String && body.isNotEmpty) {
        data = Map<String, dynamic>.from(json.decode(body) as Map);
      }
      final termsAcceptedAt = data['terms_accepted_at'] as String?;
      final termsVersion = data['terms_version'] as String?;
      if (termsAcceptedAt == null ||
          termsAcceptedAt.isEmpty ||
          DateTime.tryParse(termsAcceptedAt) == null ||
          termsVersion == null ||
          termsVersion.isEmpty) {
        return http.Response(
          json.encode({'message': 'Terms of Service acceptance is required'}),
          400,
          headers: _jsonHeaders,
        );
      }
      _lastRegistrationRequest = data;
      return http.Response(
        json.encode({
          'message': 'Registration successful',
          'terms_accepted_at': termsAcceptedAt,
          'terms_version': termsVersion,
        }),
        201,
        headers: _jsonHeaders,
      );
    }

    if (cleanPath == '/auth/logout') {
      return http.Response(
        json.encode({'message': 'Logged out successfully'}),
        200,
        headers: _jsonHeaders,
      );
    }

    if (cleanPath == '/activities') {
      Map<String, dynamic> data = {};
      if (body is Map<String, dynamic>) {
        data = body;
      } else if (body is String) {
        data = json.decode(body);
      }

      double? parsedDistanceKm;
      if (data['distance_km'] != null) {
        parsedDistanceKm = double.tryParse(data['distance_km'].toString());
      } else if (data['distance_m'] != null) {
        final meters = double.tryParse(data['distance_m'].toString());
        if (meters != null) {
          parsedDistanceKm = meters / 1000.0;
        }
      }

      final newId = _allocateActivityId();
      final nowIso = DateTime.now().toUtc().toIso8601String();
      final newActivity = {
        'id': newId,
        'title': data['title'] ?? 'Recorded Activity',
        'type': data['type'] ?? 'run',
        'user_id': _mockUser['id'],
        'is_public': data['is_public'] ?? false,
        'duration': data['duration'] != null
            ? double.tryParse(data['duration'].toString()) ?? 30.0
            : 30.0,
        'distance_km': ?parsedDistanceKm,
        'body': data['body'] ?? '',
        'created_at': nowIso,
        'started_at': nowIso,
        'source': 'manual',
      };
      _mockActivities.insert(0, newActivity);
      return http.Response(
        json.encode(newActivity),
        201,
        headers: _jsonHeaders,
      );
    }

    final postWaypointsMatch = RegExp(
      r'^/activities/(\d+)/waypoints$',
    ).firstMatch(cleanPath);
    if (postWaypointsMatch != null) {
      final activityId = int.parse(postWaypointsMatch.group(1)!);
      Map<String, dynamic> data = {};
      if (body is Map<String, dynamic>) {
        data = body;
      } else if (body is String) {
        data = json.decode(body);
      }
      final wpList = data['waypoints'] is List
          ? (data['waypoints'] as List)
                .map((w) => Map<String, dynamic>.from(w as Map))
                .toList()
          : <Map<String, dynamic>>[];
      _mockWaypoints[activityId] = wpList;
      return http.Response(
        json.encode({'inserted': wpList.length, 'waypoints': wpList}),
        201,
        headers: _jsonHeaders,
      );
    }

    final eventParticipantsMatch = RegExp(
      r'^/events/(\d+)/participants$',
    ).firstMatch(cleanPath);
    if (eventParticipantsMatch != null) {
      final eventId = int.parse(eventParticipantsMatch.group(1)!);
      final list = _mockEventParticipants.putIfAbsent(eventId, () => []);
      final currentId = _mockUser['id'];
      if (!list.any((u) => u['id'] == currentId)) {
        list.add({
          ..._mockUser,
          'joined_at': DateTime.now().toUtc().toIso8601String(),
        });
        final ev = _mockEvents.firstWhere(
          (e) => e['id'] == eventId,
          orElse: () => {},
        );
        if (ev.isNotEmpty) {
          ev['participant_count'] = (ev['participant_count'] as int? ?? 0) + 1;
        }
      }
      return http.Response(
        json.encode({'message': 'Successfully joined event'}),
        201,
        headers: _jsonHeaders,
      );
    }

    final followMatch = RegExp(r'^/users/(\d+)/follow$').firstMatch(cleanPath);
    if (followMatch != null) {
      final targetId = int.parse(followMatch.group(1)!);
      if (!_mockFollowing.any((u) => u['id'] == targetId)) {
        // Reuse a known mock user (for example one found by search).
        _mockFollowing.add(
          _mockUsers.firstWhere(
            (u) => u['id'] == targetId,
            orElse: () => {
              'id': targetId,
              'username': 'Student_$targetId',
              'email': 'student$targetId@epfl.ch',
              'role': 'student',
              'created_at': DateTime.now().toIso8601String(),
            },
          ),
        );
      }
      return http.Response(
        json.encode({'message': 'Followed user'}),
        201,
        headers: _jsonHeaders,
      );
    }

    if (cleanPath == '/health') {
      Map<String, dynamic> data = {};
      if (body is Map<String, dynamic>) {
        data = body;
      } else if (body is String) {
        data = json.decode(body);
      }
      final consentGivenAt =
          data['consent_given_at'] as String? ??
          DateTime.now().toUtc().toIso8601String();
      _mockHealth = {
        if (data['born'] != null) 'born': data['born'],
        if (data['sensitive_data'] != null)
          'sensitive_data': data['sensitive_data'],
        if (data['client_key_version'] != null)
          'client_key_version': data['client_key_version'],
        if (data['weight_kg'] != null) 'weight_kg': data['weight_kg'],
        if (data['height_cm'] != null) 'height_cm': data['height_cm'],
        'consent_given_at': consentGivenAt,
        if (data['retain_until'] != null) 'retain_until': data['retain_until'],
      };
      _dropPlaintextHealth(_mockHealth!);
      return http.Response(
        json.encode(_mockHealth),
        201,
        headers: _jsonHeaders,
      );
    }

    if (cleanPath == '/routes/generate') {
      return http.Response(
        json.encode({'data': _mockPlannedRoutes(body)}),
        200,
        headers: _jsonHeaders,
      );
    }

    return http.Response(
      json.encode({'message': 'Created'}),
      201,
      headers: _jsonHeaders,
    );
  }

  /// Three loops of roughly the requested distance, as the route planner
  /// returns them (path points are `[latitude, longitude]`).
  List<Map<String, dynamic>> _mockPlannedRoutes(dynamic body) {
    final Object? data = body is String ? json.decode(body) : body;
    final distanceKm = data is Map
        ? (data['distance_km'] as num?)?.toDouble() ?? 5.0
        : 5.0;
    return [
      for (var i = 0; i < 3; i++)
        {
          'id': i + 1,
          'length_km': double.parse(
            (distanceKm * (0.97 + 0.03 * i)).toStringAsFixed(2),
          ),
          'gain_m': 30 + 15 * i,
          'loss_m': 30 + 15 * i,
          'mean_difficulty': 0.1 + 0.05 * i,
          'max_grade_pct': 6.0 + 2.0 * i,
          'overlap_pct': 1,
          'busy_road_pct': 0,
          'path': [
            [46.5191, 6.5668],
            [46.5230, 6.5668],
            [46.5230, 6.5740],
            [46.5191, 6.5740],
            [46.5191, 6.5668],
          ],
          'difficulty': [0.1 + 0.05 * i, 0.1 + 0.05 * i, 0.1, 0.1],
        },
    ];
  }

  /// Handles PUT requests
  http.Response handlePut(String path, dynamic body) {
    final uri = Uri.parse(path.startsWith('/') ? path : '/$path');
    final cleanPath = uri.path;
    final override = requestOverride?.call('PUT', cleanPath);
    if (override != null) return override;
    final organizationResponse = _organizations.handle(
      'PUT',
      uri,
      _bodyMap(body),
    );
    if (organizationResponse != null) return organizationResponse;

    Map<String, dynamic> data = {};
    if (body is Map<String, dynamic>) {
      data = body;
    } else if (body is String) {
      data = json.decode(body);
    }

    if (cleanPath == '/users/me') {
      if (data.containsKey('username')) {
        _mockUser['username'] = data['username'];
      }
      if (data.containsKey('email')) {
        _mockUser['email'] = data['email'];
      }
      return http.Response(json.encode(_mockUser), 200, headers: _jsonHeaders);
    }

    if (cleanPath == '/users/me/key-envelope') {
      _mockKeyEnvelope = data['key_envelope'] as String?;
      return http.Response(
        json.encode({'key_envelope': _mockKeyEnvelope}),
        200,
        headers: _jsonHeaders,
      );
    }

    if (cleanPath == '/users/me/preferences') {
      data.forEach((k, v) => _mockPreferences[k] = v);
      return http.Response(
        json.encode(_mockPreferences),
        200,
        headers: _jsonHeaders,
      );
    }

    if (cleanPath == '/health') {
      if (_mockHealth != null) {
        data.forEach((k, v) => _mockHealth![k] = v);
        _dropPlaintextHealth(_mockHealth!);
      }
      return http.Response(
        json.encode(_mockHealth),
        200,
        headers: _jsonHeaders,
      );
    }

    if (cleanPath == '/auth/password') {
      if (data['key_envelope'] != null) {
        _mockKeyEnvelope = data['key_envelope'] as String;
      }
      return http.Response(
        json.encode({'message': 'Password updated successfully'}),
        200,
        headers: _jsonHeaders,
      );
    }

    final singleActivityMatch = RegExp(
      r'^/activities/(\d+)$',
    ).firstMatch(cleanPath);
    if (singleActivityMatch != null) {
      final activityId = int.parse(singleActivityMatch.group(1)!);
      final idx = _mockActivities.indexWhere((a) => a['id'] == activityId);
      if (idx != -1) {
        final updated = Map<String, dynamic>.from(_mockActivities[idx]);
        data.forEach((k, v) => updated[k] = v);
        _mockActivities[idx] = updated;
        return http.Response(
          json.encode(_mockActivities[idx]),
          200,
          headers: _jsonHeaders,
        );
      }
    }

    return http.Response(
      json.encode({'message': 'Updated'}),
      200,
      headers: _jsonHeaders,
    );
  }

  /// Handles DELETE requests
  http.Response handleDelete(String path) {
    final uri = Uri.parse(path.startsWith('/') ? path : '/$path');
    final cleanPath = uri.path;
    final override = requestOverride?.call('DELETE', cleanPath);
    if (override != null) return override;
    final organizationResponse = _organizations.handle('DELETE', uri, const {});
    if (organizationResponse != null) return organizationResponse;

    if (cleanPath == '/users/me') {
      _mockActivities.clear();
      return http.Response(
        json.encode({'message': 'Account deleted successfully'}),
        200,
        headers: _jsonHeaders,
      );
    }

    if (cleanPath == '/health') {
      _mockHealth = null;
      return http.Response(
        json.encode({'message': 'Health data deleted successfully'}),
        200,
        headers: _jsonHeaders,
      );
    }

    final eventParticipantsMatch = RegExp(
      r'^/events/(\d+)/participants$',
    ).firstMatch(cleanPath);
    if (eventParticipantsMatch != null) {
      final eventId = int.parse(eventParticipantsMatch.group(1)!);
      final list = _mockEventParticipants[eventId];
      final currentId = _mockUser['id'];
      if (list != null) {
        list.removeWhere((u) => u['id'] == currentId);
        final ev = _mockEvents.firstWhere(
          (e) => e['id'] == eventId,
          orElse: () => {},
        );
        if (ev.isNotEmpty && (ev['participant_count'] as int? ?? 0) > 0) {
          ev['participant_count'] = (ev['participant_count'] as int) - 1;
        }
      }
      return http.Response(
        json.encode({'message': 'Left event'}),
        200,
        headers: _jsonHeaders,
      );
    }

    final followMatch = RegExp(r'^/users/(\d+)/follow$').firstMatch(cleanPath);
    if (followMatch != null) {
      final targetId = int.parse(followMatch.group(1)!);
      _mockFollowing.removeWhere((u) => u['id'] == targetId);
      return http.Response(
        json.encode({'message': 'Unfollowed user'}),
        200,
        headers: _jsonHeaders,
      );
    }

    final singleActivityMatch = RegExp(
      r'^/activities/(\d+)$',
    ).firstMatch(cleanPath);
    if (singleActivityMatch != null) {
      final activityId = int.parse(singleActivityMatch.group(1)!);
      _mockActivities.removeWhere((a) => a['id'] == activityId);
      _mockWaypoints.remove(activityId);
      return http.Response(
        json.encode({'message': 'Activity deleted'}),
        200,
        headers: _jsonHeaders,
      );
    }

    return http.Response(
      json.encode({'message': 'Deleted successfully'}),
      200,
      headers: _jsonHeaders,
    );
  }

  Future<http.Response> handleUpload(
    String path, {
    required List<int> bytes,
    required String filename,
    String field = 'file',
    Map<String, String>? fields,
  }) async {
    final cleanPath = path.split('?').first;
    final override = requestOverride?.call('UPLOAD', cleanPath);
    if (override != null) return override;

    if (cleanPath == '/users/me/photo') {
      return http.Response(
        json.encode({
          'photo_url':
              'https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=400',
        }),
        200,
        headers: _jsonHeaders,
      );
    }

    if (cleanPath == '/activities/import-fit') {
      final meta = FitDecoder.parseMetadata(Uint8List.fromList(bytes));
      final newActivityId =
          (_mockActivities
              .map((a) => a['id'] as int)
              .fold(200, (max, id) => id > max ? id : max)) +
          1;
      final defaultTitle = switch (meta.sport) {
        'run' => 'Running',
        'cycle' => 'Cycling',
        'walk' => 'Walking',
        'hike' => 'Hiking',
        'swim' => 'Swimming',
        _ => 'Imported FIT activity',
      };
      final newActivity = <String, dynamic>{
        'id': newActivityId,
        'title': defaultTitle,
        'type': meta.sport,
        'user_id': _mockUser['id'],
        'is_public': false,
        'duration': meta.durationMinutes ?? 45.0,
        'distance_km': meta.distanceKm ?? 5.2,
        'has_fit': true,
        'created_at':
            meta.startTime?.toUtc().toIso8601String() ??
            DateTime.now().toUtc().toIso8601String(),
      };
      _mockActivities.insert(0, newActivity);
      _mockWaypoints[newActivityId] = meta.waypoints.length >= 2
          ? List<Map<String, dynamic>>.from(meta.waypoints)
          : List<Map<String, dynamic>>.from(_defaultMockWaypoints);
      return http.Response(
        json.encode(newActivity),
        201,
        headers: _jsonHeaders,
      );
    }

    final activityFitMatch = RegExp(
      r'^/activities/(\d+)/fit$',
    ).firstMatch(cleanPath);
    if (activityFitMatch != null) {
      final actId = int.parse(activityFitMatch.group(1)!);
      final meta = FitDecoder.parseMetadata(Uint8List.fromList(bytes));
      final waypointsToUse = meta.waypoints.length >= 2
          ? List<Map<String, dynamic>>.from(meta.waypoints)
          : List<Map<String, dynamic>>.from(_defaultMockWaypoints);
      _mockWaypoints[actId] = waypointsToUse;

      final idx = _mockActivities.indexWhere((a) => a['id'] == actId);
      if (idx != -1) {
        final current = Map<String, dynamic>.from(_mockActivities[idx]);
        current['has_fit'] = true;
        if (meta.sport != 'other') {
          current['type'] = meta.sport;
        }
        if (meta.durationMinutes != null && meta.durationMinutes! > 0) {
          current['duration'] = meta.durationMinutes;
        }
        if (meta.distanceKm != null && meta.distanceKm! > 0) {
          current['distance_km'] = meta.distanceKm;
        }
        _mockActivities[idx] = current;
        return http.Response(json.encode(current), 200, headers: _jsonHeaders);
      }
      return http.Response(
        json.encode({'message': 'Activity not found'}),
        404,
        headers: _jsonHeaders,
      );
    }

    final eventImportMatch = RegExp(
      r'^/events/(\d+)/import-fit$',
    ).firstMatch(cleanPath);
    if (eventImportMatch != null) {
      final eventId = int.parse(eventImportMatch.group(1)!);
      final meta = FitDecoder.parseMetadata(Uint8List.fromList(bytes));
      final waypointsToUse = meta.waypoints.length >= 2
          ? List<Map<String, dynamic>>.from(meta.waypoints)
          : List<Map<String, dynamic>>.from(_defaultMockWaypoints);
      _mockEventWaypoints[eventId] = waypointsToUse;

      final event = _mockEvents.firstWhere(
        (e) => e['id'] == eventId,
        orElse: () => {},
      );
      if (event.isNotEmpty) {
        final resolvedSport = meta.sport != 'other' ? meta.sport : 'run';
        event['sport'] = resolvedSport;
        if (meta.distanceKm != null && meta.distanceKm! > 0) {
          event['distance_m'] = meta.distanceKm! * 1000.0;
        }
        if (meta.durationMinutes != null && meta.durationMinutes! > 0) {
          event['duration_minutes'] = meta.durationMinutes;
        }
      }

      final participants = _mockEventParticipants[eventId] ?? [_mockUser];
      for (final p in participants) {
        final pId = p['id'] as int;
        final newActId =
            (_mockActivities
                .map((a) => a['id'] as int)
                .fold(200, (max, id) => id > max ? id : max)) +
            1;
        final newAct = <String, dynamic>{
          'id': newActId,
          'title': event['title'] ?? 'Event Outing',
          'type': meta.sport != 'other' ? meta.sport : 'run',
          'user_id': pId,
          'is_public': true,
          'has_fit': true,
          'is_from_event': true,
          'event_id': eventId,
          'duration': meta.durationMinutes ?? 45.0,
          'distance_km':
              meta.distanceKm ??
              (((event['distance_m'] as num?)?.toDouble() ?? 5000.0) / 1000.0),
          'created_at':
              event['start_time'] ?? DateTime.now().toUtc().toIso8601String(),
        };
        _mockActivities.insert(0, newAct);
        _mockWaypoints[newActId] = List<Map<String, dynamic>>.from(
          waypointsToUse,
        );
      }

      return http.Response(
        json.encode({
          'inserted': waypointsToUse.length,
          'waypoints': waypointsToUse,
          'distributed_participants': participants.length,
        }),
        201,
        headers: _jsonHeaders,
      );
    }

    return http.Response(
      json.encode({'message': 'Uploaded successfully'}),
      200,
      headers: _jsonHeaders,
    );
  }

  void clearEventWaypoints([int? eventId]) {
    if (eventId != null) {
      _mockEventWaypoints.remove(eventId);
      final ev = _mockEvents.firstWhere(
        (e) => e['id'] == eventId,
        orElse: () => {},
      );
      if (ev.isNotEmpty) {
        ev.remove('duration_minutes');
        ev.remove('sport');
        if (eventId == 104) ev['distance_m'] = 5000.0;
      }
    } else {
      _mockEventWaypoints.clear();
      for (final ev in _mockEvents) {
        ev.remove('duration_minutes');
        ev.remove('sport');
        if (ev['id'] == 104) ev['distance_m'] = 5000.0;
      }
    }
  }

  void resetMockOrganizations() => _organizations.reset();

  static Map<String, dynamic> _bodyMap(dynamic body) {
    if (body is Map<String, dynamic>) return body;
    if (body is String && body.isNotEmpty) {
      final decoded = json.decode(body);
      if (decoded is Map<String, dynamic>) return decoded;
    }
    return const {};
  }

  void resetMockHealth({Map<String, dynamic>? health}) {
    _mockHealth = health != null
        ? Map<String, dynamic>.from(health)
        : _buildInitialHealth();
    _mockKeyEnvelope = null;
  }

  void resetMockRegistration() {
    _lastRegistrationRequest = null;
  }

  static DateTime _activityEffectiveDateUtc(Map<String, dynamic> activity) {
    final raw =
        (activity['started_at'] as String?) ??
        (activity['created_at'] as String?);
    return (raw != null ? DateTime.tryParse(raw) : null)?.toUtc() ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
  }

  static String _encodeActivityCursor(Map<String, dynamic> activity) {
    final dateIso = _activityEffectiveDateUtc(activity).toIso8601String();
    final id = activity['id'] as int? ?? 0;
    return base64Url.encode(utf8.encode('$dateIso|$id'));
  }

  static (DateTime, int)? _decodeActivityCursor(String cursor) {
    try {
      final raw = utf8.decode(base64Url.decode(cursor));
      final sep = raw.lastIndexOf('|');
      if (sep <= 0 || sep >= raw.length - 1) return null;
      final dt = DateTime.tryParse(raw.substring(0, sep))?.toUtc();
      final id = int.tryParse(raw.substring(sep + 1));
      if (dt == null || id == null) return null;
      return (dt, id);
    } catch (_) {
      return null;
    }
  }

  http.Response _handleGetMyActivities(Uri uri) {
    int effectiveLimit = 20;
    final limitParam = uri.queryParameters['limit'];
    if (limitParam != null) {
      final parsed = int.tryParse(limitParam);
      if (parsed == null || parsed < 1) {
        return http.Response(
          json.encode({'message': 'Invalid limit parameter'}),
          400,
          headers: _jsonHeaders,
        );
      }
      effectiveLimit = parsed > 100 ? 100 : parsed;
    }

    bool? publicFilter;
    final publicParam = uri.queryParameters['public'];
    if (publicParam != null) {
      final lower = publicParam.toLowerCase();
      if (lower == 'true') {
        publicFilter = true;
      } else if (lower == 'false') {
        publicFilter = false;
      } else {
        return http.Response(
          json.encode({'message': 'Invalid public parameter'}),
          400,
          headers: _jsonHeaders,
        );
      }
    }

    DateTime? afterUtc;
    final afterParam = uri.queryParameters['after'];
    if (afterParam != null && afterParam.isNotEmpty) {
      afterUtc = DateTime.tryParse(afterParam)?.toUtc();
      if (afterUtc == null) {
        return http.Response(
          json.encode({'message': 'Invalid after parameter'}),
          400,
          headers: _jsonHeaders,
        );
      }
    }

    DateTime? beforeUtc;
    final beforeParam = uri.queryParameters['before'];
    if (beforeParam != null && beforeParam.isNotEmpty) {
      beforeUtc = DateTime.tryParse(beforeParam)?.toUtc();
      if (beforeUtc == null) {
        return http.Response(
          json.encode({'message': 'Invalid before parameter'}),
          400,
          headers: _jsonHeaders,
        );
      }
    }

    (DateTime, int)? cursorTuple;
    final cursorParam = uri.queryParameters['cursor'];
    if (cursorParam != null && cursorParam.isNotEmpty) {
      cursorTuple = _decodeActivityCursor(cursorParam);
      if (cursorTuple == null) {
        return http.Response(
          json.encode({'message': 'Invalid cursor parameter'}),
          400,
          headers: _jsonHeaders,
        );
      }
    }

    final typeParam = uri.queryParameters['type']?.toLowerCase().trim();
    final currentUserId = _mockUser['id'];

    final matching =
        _mockActivities.where((activity) {
          if (activity['user_id'] != currentUserId) return false;
          if (typeParam != null && typeParam.isNotEmpty) {
            final rowType = (activity['type'] as String? ?? '')
                .toLowerCase()
                .trim();
            if (rowType != typeParam) return false;
          }
          if (publicFilter != null &&
              (activity['is_public'] as bool? ?? false) != publicFilter) {
            return false;
          }
          final rowDate = _activityEffectiveDateUtc(activity);
          if (afterUtc != null && rowDate.isBefore(afterUtc)) return false;
          if (beforeUtc != null && rowDate.isAfter(beforeUtc)) return false;
          if (cursorTuple != null) {
            final (cursorDate, cursorId) = cursorTuple;
            final rowId = activity['id'] as int? ?? 0;
            final strictlyBefore =
                rowDate.isBefore(cursorDate) ||
                (rowDate.isAtSameMomentAs(cursorDate) && rowId < cursorId);
            if (!strictlyBefore) return false;
          }
          return true;
        }).toList()..sort((a, b) {
          final dateCmp = _activityEffectiveDateUtc(
            b,
          ).compareTo(_activityEffectiveDateUtc(a));
          if (dateCmp != 0) return dateCmp;
          return (b['id'] as int? ?? 0).compareTo(a['id'] as int? ?? 0);
        });

    final hasMore = matching.length > effectiveLimit;
    final pageItems = hasMore ? matching.sublist(0, effectiveLimit) : matching;
    final nextCursor = hasMore && pageItems.isNotEmpty
        ? _encodeActivityCursor(pageItems.last)
        : null;

    return http.Response(
      json.encode({
        'data': pageItems,
        'meta': {
          'limit': effectiveLimit,
          'has_more': hasMore,
          'next_cursor': nextCursor,
        },
      }),
      200,
      headers: _jsonHeaders,
    );
  }

  Map<String, dynamic> _computeStatsBucket(
    List<Map<String, dynamic>> rows, {
    String? sportFilter,
  }) {
    final activities = rows.map(Activity.fromJson).toList();
    final waypointsById = <int, List<Waypoint>>{
      for (final act in activities)
        if (_mockWaypoints[act.id] != null)
          act.id: _mockWaypoints[act.id]!.map(Waypoint.fromJson).toList(),
    };
    return DisciplineSummary.fromActivities(
      activities,
      waypointsById,
      sport: sportFilter,
      includeTracks: false,
    ).toStatsJson();
  }

  http.Response _handleGetMyActivityStats(Uri uri) {
    DateTime? afterUtc;
    final afterParam = uri.queryParameters['after'];
    if (afterParam != null && afterParam.isNotEmpty) {
      afterUtc = DateTime.tryParse(afterParam)?.toUtc();
      if (afterUtc == null) {
        return http.Response(
          json.encode({'message': 'Invalid after parameter'}),
          400,
          headers: _jsonHeaders,
        );
      }
    }

    DateTime? beforeUtc;
    final beforeParam = uri.queryParameters['before'];
    if (beforeParam != null && beforeParam.isNotEmpty) {
      beforeUtc = DateTime.tryParse(beforeParam)?.toUtc();
      if (beforeUtc == null) {
        return http.Response(
          json.encode({'message': 'Invalid before parameter'}),
          400,
          headers: _jsonHeaders,
        );
      }
    }

    final groupBy = uri.queryParameters['group_by']?.trim().toLowerCase();
    if (groupBy != null && groupBy.isNotEmpty && groupBy != 'type') {
      return http.Response(
        json.encode({'message': 'Invalid group_by parameter'}),
        400,
        headers: _jsonHeaders,
      );
    }

    final typeParam = uri.queryParameters['type']?.trim();
    final ActivityType? filterType = (typeParam != null && typeParam.isNotEmpty)
        ? ActivityType.fromKey(typeParam)
        : null;

    final currentUserId = _mockUser['id'];
    final owned = _mockActivities.where((activity) {
      if (activity['user_id'] != currentUserId) return false;
      if (filterType != null &&
          ActivityType.fromKey(activity['type'] as String? ?? '') !=
              filterType) {
        return false;
      }
      final rowDate = _activityEffectiveDateUtc(activity);
      if (afterUtc != null && rowDate.isBefore(afterUtc)) return false;
      if (beforeUtc != null && rowDate.isAfter(beforeUtc)) return false;
      return true;
    }).toList();

    final headers = <String, String>{
      ..._jsonHeaders,
      'cache-control': 'no-store',
    };

    if (groupBy == 'type') {
      final grouped = <String, List<Map<String, dynamic>>>{};
      for (final row in owned) {
        final key = ActivityType.fromKey(row['type'] as String? ?? '').key;
        grouped.putIfAbsent(key, () => <Map<String, dynamic>>[]).add(row);
      }
      final data = <String, dynamic>{
        for (final entry in grouped.entries)
          entry.key: _computeStatsBucket(entry.value, sportFilter: entry.key),
      };
      return http.Response(json.encode({'data': data}), 200, headers: headers);
    }

    final payload = _computeStatsBucket(owned, sportFilter: filterType?.key);
    return http.Response(json.encode(payload), 200, headers: headers);
  }

  http.Response _handleGetFollowList(
    List<Map<String, dynamic>> source,
    Uri uri,
  ) {
    final limitParam = uri.queryParameters['limit'];
    final parsedLimit = limitParam != null ? int.tryParse(limitParam) : null;
    final limit = (parsedLimit != null && parsedLimit > 0) ? parsedLimit : 20;

    final cursorParam = uri.queryParameters['cursor'];
    final cursor = cursorParam != null ? int.tryParse(cursorParam) : null;

    final sorted = List<Map<String, dynamic>>.from(source)
      ..sort((a, b) => (b['id'] as int? ?? 0).compareTo(a['id'] as int? ?? 0));
    final filtered = cursor == null
        ? sorted
        : sorted.where((u) => (u['id'] as int? ?? 0) < cursor).toList();
    final page = filtered.length > limit
        ? filtered.sublist(0, limit)
        : filtered;
    final data = [for (final user in page) Map.of(user)..remove('email')];

    return http.Response(
      json.encode({
        'data': data,
        'meta': {
          'total': source.length,
          'limit': limit,
          'has_more': page.length == limit,
          'next_cursor': page.isNotEmpty ? page.last['id'] : null,
        },
      }),
      200,
      headers: _jsonHeaders,
    );
  }

  http.Response _handleGetMyEvents(Uri uri) {
    final limitParam = uri.queryParameters['limit'];
    final parsedLimit = limitParam != null ? int.tryParse(limitParam) : null;
    final limit = (parsedLimit != null && parsedLimit > 0 ? parsedLimit : 20)
        .clamp(1, 100);

    final offsetParam = uri.queryParameters['offset'];
    final parsedOffset = offsetParam != null ? int.tryParse(offsetParam) : null;
    final offset = (parsedOffset != null && parsedOffset > 0)
        ? parsedOffset
        : 0;

    final afterParam = uri.queryParameters['after'];
    final afterDate = afterParam != null ? DateTime.tryParse(afterParam) : null;
    final beforeParam = uri.queryParameters['before'];
    final beforeDate = beforeParam != null
        ? DateTime.tryParse(beforeParam)
        : null;

    final currentUserId = _mockUser['id'];
    final joined = <Map<String, dynamic>>[];
    for (final event in _mockEvents) {
      final eventId = event['id'] as int?;
      if (eventId == null) continue;
      final participants = _mockEventParticipants[eventId];
      if (participants == null) continue;
      final membership = participants
          .where((u) => u['id'] == currentUserId)
          .firstOrNull;
      if (membership == null) continue;

      final start = DateTime.tryParse(event['start_time'] as String? ?? '');
      if (afterDate != null && (start == null || !start.isAfter(afterDate))) {
        continue;
      }
      if (beforeDate != null &&
          (start == null || !start.isBefore(beforeDate))) {
        continue;
      }

      joined.add({...event, 'joined_at': membership['joined_at']});
    }

    joined.sort((a, b) {
      final aStart = DateTime.tryParse(a['start_time'] as String? ?? '');
      final bStart = DateTime.tryParse(b['start_time'] as String? ?? '');
      if (aStart != null && bStart != null) {
        final cmp = aStart.compareTo(bStart);
        if (cmp != 0) return cmp;
      }
      return (a['id'] as int? ?? 0).compareTo(b['id'] as int? ?? 0);
    });

    final total = joined.length;
    final page = offset >= total
        ? const <Map<String, dynamic>>[]
        : joined.sublist(
            offset,
            (offset + limit) > total ? total : offset + limit,
          );

    return http.Response(
      json.encode({
        'data': page,
        'meta': {
          'total': total,
          'limit': limit,
          'offset': offset,
          'has_more': offset + page.length < total,
        },
      }),
      200,
      headers: _jsonHeaders,
    );
  }

  void seedMockFollowers(List<Map<String, dynamic>> followers) {
    _mockFollowers
      ..clear()
      ..addAll(followers.map((u) => Map<String, dynamic>.from(u)));
  }

  void seedMockFollowing(List<Map<String, dynamic>> following) {
    _mockFollowing
      ..clear()
      ..addAll(following.map((u) => Map<String, dynamic>.from(u)));
  }

  void resetMockFollows() {
    _mockFollowers
      ..clear()
      ..addAll(_buildInitialFollowers());
    _mockFollowing
      ..clear()
      ..addAll(_buildInitialFollowing());
  }

  void seedMockActivities(List<Map<String, dynamic>> activities) {
    _mockActivities
      ..clear()
      ..addAll(activities.map((a) => Map<String, dynamic>.from(a)));
  }

  void resetMockActivities() {
    setMockUserProfile(userId: 1);
    _lastAllocatedActivityId = 208;
    _mockActivities
      ..clear()
      ..addAll(_buildInitialActivities());
    _mockWaypoints
      ..clear()
      ..addAll(_buildInitialWaypoints());
  }
}
