import 'dart:convert';
import 'package:http/http.dart' as http;

import '../models/activity_type.dart';
import '../models/organization.dart';

/// Mock backend for partner organizations, their relayed Strava events and
/// their administration (docs/api/organizations.md). [MockDataService] owns
/// one instance and forwards matching requests to [handle].
class MockOrganizationStore {
  MockOrganizationStore({required this.currentUser, required this.findUser}) {
    reset();
  }

  /// The signed-in mock user (`id`, `role`, ...).
  final Map<String, dynamic> Function() currentUser;

  /// A mock user by id, for community managers.
  final Map<String, dynamic>? Function(int id) findUser;

  static const Map<String, String> _jsonHeaders = {
    'content-type': 'application/json; charset=utf-8',
  };

  final List<Map<String, dynamic>> _organizations = [];
  final List<Map<String, dynamic>> _events = [];
  final List<Map<String, dynamic>> _proposals = [];
  final Map<int, Set<int>> _followedByUser = {};
  final Map<int, List<int>> _managers = {};
  int _nextOrganizationId = 1;
  int _nextProposalId = 1;

  int get _userId => currentUser()['id'] as int;
  bool get _isAdmin => currentUser()['role'] == 'admin';
  Set<int> get _followed => _followedByUser.putIfAbsent(_userId, () => {});

  /// Restores the initial data.
  void reset() {
    String inDays(int days, [int hour = 18]) {
      final day = DateTime.now().add(Duration(days: days));
      return DateTime(day.year, day.month, day.day, hour).toIso8601String();
    }

    _organizations
      ..clear()
      ..addAll([
        _organization(
          1,
          'Lakeside Runners',
          'Weekly runs along the lake for all levels.',
          ['run'],
          followers: 42,
        ),
        _organization(
          2,
          'Campus Road Cycling',
          'Road rides from campus, from easy spins to long climbs.',
          ['cycle'],
          followers: 27,
        ),
        _organization(
          3,
          'Leman Triathlon Club',
          'Swim, bike and run sessions around the lake.',
          ['swim', 'cycle', 'run'],
          followers: 15,
          status: 'paused',
        ),
      ]);
    _nextOrganizationId = 4;

    _events
      ..clear()
      ..addAll([
        _event(201, 1, 'Thursday Lake Run', inDays(1), 'run'),
        _event(202, 1, 'Sunday Long Run', inDays(5, 9), 'run', pinned: true),
        _event(203, 2, 'Evening Spin to Morges', inDays(2), 'cycle'),
        _event(204, 2, 'Jura Climbing Ride', inDays(8, 8), 'cycle'),
        _event(205, 3, 'Open Water Swim', inDays(3, 7), 'swim'),
        _event(206, 1, 'Track Session (cancelled)', inDays(4), 'run')
          ..['is_hidden'] = true,
      ]);

    _proposals
      ..clear()
      ..addAll([
        _proposal(
          1,
          'Dorigny Cycling Club',
          'Road rides from campus every Saturday.',
          'Alex Martin',
          daysAgo: 1,
        ),
        _proposal(
          2,
          'Lausanne Trail Runners',
          'Trail runs in the Jorat woods.',
          'Sam Keller',
          daysAgo: 3,
        ),
        _proposal(
            3,
            'Night Riders',
            'Late-night rides.',
            'Chris Roth',
            daysAgo: 10,
          )
          ..['status'] = 'rejected'
          ..['rejection_reason'] = 'The club has no public Strava page.',
      ]);
    _nextProposalId = 4;

    _followedByUser
      ..clear()
      ..[1] = {1};
    _managers
      ..clear()
      ..[1] = [3];
  }

  Map<String, dynamic> _organization(
    int id,
    String name,
    String description,
    List<String> sportTypes, {
    required int followers,
    String status = 'active',
  }) {
    final clubId = '${1000 + id}';
    return {
      'id': id,
      'name': name,
      'description': description,
      'logo_url': null,
      'strava_club_id': clubId,
      'strava_url': 'https://www.strava.com/clubs/$clubId',
      'sport_types': sportTypes,
      'city': 'Lausanne',
      'follower_count': followers,
      'status': status,
    };
  }

  Map<String, dynamic> _event(
    int id,
    int organizationId,
    String title,
    String start,
    String sport, {
    bool pinned = false,
  }) {
    final startTime = DateTime.parse(start);
    return {
      'id': id,
      'title': title,
      'body': '',
      'start_time': startTime.toUtc().toIso8601String(),
      'end_time': startTime
          .add(const Duration(hours: 1))
          .toUtc()
          .toIso8601String(),
      'sport': sport,
      'participant_count': 0,
      'created_at': DateTime.now().toUtc().toIso8601String(),
      'source': 'strava',
      'strava_url':
          'https://www.strava.com/clubs/${1000 + organizationId}/group_events/$id',
      'organization_id': organizationId,
      'is_pinned': pinned,
      'is_hidden': false,
    };
  }

  Map<String, dynamic> _proposal(
    int id,
    String clubName,
    String description,
    String contactName, {
    required int daysAgo,
  }) {
    final slug = clubName.toLowerCase().replaceAll(' ', '-');
    return {
      'id': id,
      'club_name': clubName,
      'strava_url': 'https://www.strava.com/clubs/$slug',
      'description': description,
      'contact_name': contactName,
      'contact_email':
          '${contactName.toLowerCase().replaceAll(' ', '.')}@epfl.ch',
      'is_organizer': true,
      'status': 'pending',
      'rejection_reason': null,
      'submitted_at': DateTime.now()
          .subtract(Duration(days: daysAgo))
          .toUtc()
          .toIso8601String(),
    };
  }

  Map<String, dynamic>? _findOrganization(int id) {
    for (final o in _organizations) {
      if (o['id'] == id) return o;
    }
    return null;
  }

  bool _isActive(Map<String, dynamic>? organization) =>
      organization != null && organization['status'] == 'active';

  Map<String, dynamic> _organizationJson(Map<String, dynamic> o) =>
      Map.of(o)..['is_followed'] = _followed.contains(o['id']);

  Map<String, dynamic> _eventJson(
    Map<String, dynamic> e, {
    bool admin = false,
  }) {
    final o = _findOrganization(e['organization_id'] as int)!;
    final json = Map.of(e)
      ..['organization'] = {
        'id': o['id'],
        'name': o['name'],
        'logo_url': o['logo_url'],
      };
    if (!admin) json.remove('is_hidden');
    return json;
  }

  bool _isVisible(Map<String, dynamic> e) =>
      e['is_hidden'] != true &&
      _isActive(_findOrganization(e['organization_id'] as int));

  /// Relayed events a user can see: not hidden, from active organizations.
  List<Map<String, dynamic>> visibleEvents() =>
      _events.where(_isVisible).map(_eventJson).toList();

  /// A visible relayed event, or null.
  Map<String, dynamic>? visibleEvent(int id) {
    for (final e in _events) {
      if (e['id'] == id && _isVisible(e)) return _eventJson(e);
    }
    return null;
  }

  /// Applies the `organization_ids` and `followed_only` filters of
  /// `GET /events`. Events without an organization never match them.
  List<Map<String, dynamic>> filterEvents(
    List<Map<String, dynamic>> events,
    Map<String, String> query,
  ) {
    final ids = query['organization_ids']
        ?.split(',')
        .map((s) => int.tryParse(s.trim()))
        .whereType<int>()
        .toSet();
    final followedOnly = query['followed_only'] == 'true';
    return events.where((e) {
      final organizationId = e['organization_id'] as int?;
      if (ids != null && !ids.contains(organizationId)) return false;
      if (followedOnly && !_followed.contains(organizationId)) return false;
      return true;
    }).toList();
  }

  http.Response _ok(Object body, [int status = 200]) =>
      http.Response(json.encode(body), status, headers: _jsonHeaders);

  http.Response _error(String message, int status) =>
      _ok({'message': message}, status);

  http.Response _list(List<Map<String, dynamic>> items) => _ok({'data': items});

  /// Answers an organization or admin request, or returns null when [uri]
  /// is not one of them.
  http.Response? handle(String method, Uri uri, Map<String, dynamic> body) {
    final path = uri.path;
    if (path.startsWith('/admin/')) {
      if (!_isAdmin) return _error('Forbidden', 403);
      return _handleAdmin(method, path, uri.queryParameters, body);
    }

    if (method == 'GET' && path == '/organizations') {
      final q = (uri.queryParameters['q'] ?? '').trim().toLowerCase();
      var items = _organizations
          .where(_isActive)
          .where((o) => (o['name'] as String).toLowerCase().contains(q))
          .map(_organizationJson)
          .toList();
      final offset = int.tryParse(uri.queryParameters['offset'] ?? '') ?? 0;
      final limit = int.tryParse(uri.queryParameters['limit'] ?? '');
      items = items.skip(offset).toList();
      if (limit != null) items = items.take(limit).toList();
      return _list(items);
    }

    if (method == 'GET' && path == '/users/me/organizations') {
      return _list(
        _organizations
            .where((o) => _followed.contains(o['id']))
            .map(_organizationJson)
            .toList(),
      );
    }

    if (method == 'GET' && path == '/users/me/organization-proposals') {
      return _list(
        _proposals.where((p) => p['submitted_by'] == _userId).toList(),
      );
    }

    if (method == 'POST' && path == '/organization-proposals') {
      return _submitProposal(body);
    }

    final match = RegExp(
      r'^/organizations/(\d+)(/events|/followers)?$',
    ).firstMatch(path);
    if (match == null) return _rejectRelayedSignUp(method, path);
    final organization = _findOrganization(int.parse(match.group(1)!));
    // A user can always leave a club they follow, even a paused one.
    final isUnfollow = method == 'DELETE' && match.group(2) == '/followers';
    if (organization == null || (!isUnfollow && !_isActive(organization))) {
      return _error('Organization not found', 404);
    }
    final id = organization['id'] as int;

    switch ((method, match.group(2))) {
      case ('GET', null):
        return _ok(_organizationJson(organization));
      case ('GET', '/events'):
        final after = DateTime.tryParse(uri.queryParameters['after'] ?? '');
        final events =
            _events
                .where((e) => e['organization_id'] == id && _isVisible(e))
                .where(
                  (e) =>
                      after == null ||
                      DateTime.parse(e['start_time'] as String).isAfter(after),
                )
                .map(_eventJson)
                .toList()
              ..sort(
                (a, b) => (a['start_time'] as String).compareTo(
                  b['start_time'] as String,
                ),
              );
        return _list(events);
      case ('POST', '/followers'):
        if (!_followed.add(id)) return _error('Already following', 409);
        organization['follower_count'] =
            (organization['follower_count'] as int) + 1;
        return _ok({'follower_count': organization['follower_count']}, 201);
      case ('DELETE', '/followers'):
        if (!_followed.remove(id)) return _error('Not following', 404);
        organization['follower_count'] =
            (organization['follower_count'] as int) - 1;
        return _ok({'follower_count': organization['follower_count']});
    }
    return null;
  }

  /// People sign up for relayed events on Strava, not in Campus Motion.
  http.Response? _rejectRelayedSignUp(String method, String path) {
    if (method == 'GET') return null;
    final match = RegExp(r'^/events/(\d+)/participants$').firstMatch(path);
    if (match == null) return null;
    final id = int.parse(match.group(1)!);
    if (!_events.any((e) => e['id'] == id)) return null;
    return _error('Sign up for this event on Strava', 409);
  }

  http.Response _submitProposal(Map<String, dynamic> body) {
    for (final key in [
      'club_name',
      'strava_url',
      'description',
      'contact_name',
      'contact_email',
    ]) {
      if (body[key] != null && body[key] is! String) {
        return _error('$key must be text', 400);
      }
    }
    String field(String key) => (body[key] as String? ?? '').trim();
    const required = [
      'club_name',
      'strava_url',
      'contact_name',
      'contact_email',
    ];
    for (final key in required) {
      if (field(key).isEmpty) return _error('$key is required', 400);
    }
    if (body['is_organizer'] != true) {
      return _error('The club organizer must agree to the listing', 400);
    }
    final stravaUrl = field('strava_url');
    if (!isStravaClubUrl(stravaUrl)) {
      return _error('strava_url must be a Strava club link', 400);
    }
    final known =
        _organizations.any((o) => o['strava_url'] == stravaUrl) ||
        _proposals.any(
          (p) => p['strava_url'] == stravaUrl && p['status'] == 'pending',
        );
    if (known) {
      return _error('This club has already been proposed', 409);
    }
    final proposal = {
      'id': _nextProposalId++,
      'club_name': field('club_name'),
      'strava_url': stravaUrl,
      'description': field('description'),
      'contact_name': field('contact_name'),
      'contact_email': field('contact_email'),
      'is_organizer': true,
      'status': 'pending',
      'rejection_reason': null,
      'submitted_at': DateTime.now().toUtc().toIso8601String(),
      'submitted_by': _userId,
    };
    _proposals.add(proposal);
    return _ok(proposal, 201);
  }

  http.Response? _handleAdmin(
    String method,
    String path,
    Map<String, String> query,
    Map<String, dynamic> body,
  ) {
    if (method == 'GET' && path == '/admin/organization-proposals') {
      final status = query['status'];
      final items =
          _proposals
              .where((p) => status == null || p['status'] == status)
              .toList()
            ..sort(
              (a, b) => (b['submitted_at'] as String).compareTo(
                a['submitted_at'] as String,
              ),
            );
      return _list(items);
    }

    final proposalMatch = RegExp(
      r'^/admin/organization-proposals/(\d+)/(approve|reject)$',
    ).firstMatch(path);
    if (method == 'POST' && proposalMatch != null) {
      final id = int.parse(proposalMatch.group(1)!);
      final proposal = _proposals.where((p) => p['id'] == id).firstOrNull;
      if (proposal == null) return _error('Proposal not found', 404);
      if (proposal['status'] != 'pending') {
        return _error('This proposal has already been reviewed', 409);
      }
      if (proposalMatch.group(2) == 'reject') {
        final reason = (body['reason'] as String? ?? '').trim();
        if (reason.length < 10) {
          return _error('A reason of at least 10 characters is required', 400);
        }
        proposal
          ..['status'] = 'rejected'
          ..['rejection_reason'] = reason;
        return _ok(proposal);
      }
      final invalid = _relayFieldsError(body, required: true);
      if (invalid != null) return invalid;
      proposal['status'] = 'approved';
      final organization = {
        'id': _nextOrganizationId++,
        'name': proposal['club_name'],
        'description': proposal['description'],
        'logo_url': null,
        'strava_club_id': body['strava_club_id'],
        'strava_url': proposal['strava_url'],
        'sport_types': List<String>.from(body['sport_types'] as List),
        'city': null,
        'follower_count': 0,
        'status': 'active',
      };
      _organizations.add(organization);
      return _ok(_organizationJson(organization));
    }

    if (method == 'GET' && path == '/admin/organizations') {
      final status = query['status'];
      return _list(
        _organizations
            .where((o) => status == null || o['status'] == status)
            .map(_organizationJson)
            .toList(),
      );
    }

    final organizationMatch = RegExp(
      r'^/admin/organizations/(\d+)(?:/managers(?:/(\d+))?)?$',
    ).firstMatch(path);
    if (organizationMatch != null) {
      final organization = _findOrganization(
        int.parse(organizationMatch.group(1)!),
      );
      if (organization == null) return _error('Organization not found', 404);
      final isManagers = path.contains('/managers');
      final userId = int.tryParse(organizationMatch.group(2) ?? '');
      if (!isManagers && method == 'PUT') {
        return _updateOrganization(organization, body);
      }
      if (isManagers) {
        return _handleManagers(method, organization['id'] as int, userId);
      }
    }

    if (method == 'GET' && path == '/admin/events') {
      final after = DateTime.tryParse(query['after'] ?? '');
      final organizationId = int.tryParse(query['organization_id'] ?? '');
      final source = query['source'];
      return _list(
        _events
            .where(
              (e) =>
                  (after == null ||
                      DateTime.parse(
                        e['start_time'] as String,
                      ).isAfter(after)) &&
                  (organizationId == null ||
                      e['organization_id'] == organizationId) &&
                  (source == null || e['source'] == source),
            )
            .map((e) => _eventJson(e, admin: true))
            .toList()
          ..sort(
            (a, b) => (a['start_time'] as String).compareTo(
              b['start_time'] as String,
            ),
          ),
      );
    }

    final eventMatch = RegExp(r'^/admin/events/(\d+)$').firstMatch(path);
    if (method == 'PUT' && eventMatch != null) {
      final id = int.parse(eventMatch.group(1)!);
      final event = _events.where((e) => e['id'] == id).firstOrNull;
      if (event == null) return _error('Event not found', 404);
      for (final key in ['is_hidden', 'is_pinned']) {
        if (body[key] is bool) event[key] = body[key];
      }
      return _ok(_eventJson(event, admin: true));
    }

    return _error('Not found', 404);
  }

  http.Response _updateOrganization(
    Map<String, dynamic> organization,
    Map<String, dynamic> body,
  ) {
    if (body.containsKey('status') &&
        body['status'] != 'active' &&
        body['status'] != 'paused') {
      return _error('status must be active or paused', 400);
    }
    final name = body['name'];
    if (body.containsKey('name') && (name is! String || name.trim().isEmpty)) {
      return _error('name cannot be empty', 400);
    }
    final invalid = _relayFieldsError(
      body,
      required: false,
      organizationId: organization['id'] as int,
    );
    if (invalid != null) return invalid;
    for (final key in [
      'name',
      'description',
      'logo_url',
      'strava_club_id',
      'sport_types',
      'status',
    ]) {
      if (body.containsKey(key)) organization[key] = body[key];
    }
    return _ok(_organizationJson(organization));
  }

  /// Checks `strava_club_id` (digits, used by no other club: the relay
  /// matches announcement emails to clubs with it) and `sport_types` (at
  /// least one [ActivityType] key). On approval both are [required].
  http.Response? _relayFieldsError(
    Map<String, dynamic> body, {
    required bool required,
    int? organizationId,
  }) {
    // null unlinks a club from Strava (the relay then ignores it).
    if (required ||
        (body.containsKey('strava_club_id') &&
            body['strava_club_id'] != null)) {
      final clubId = body['strava_club_id'];
      if (clubId is! String || !RegExp(r'^\d+$').hasMatch(clubId)) {
        return _error(
          'strava_club_id is required: the number in the club page link',
          400,
        );
      }
      final taken = _organizations.any(
        (o) => o['strava_club_id'] == clubId && o['id'] != organizationId,
      );
      if (taken) {
        return _error('Another club already uses this Strava club id', 409);
      }
    }
    if (required || body.containsKey('sport_types')) {
      final types = body['sport_types'];
      final valid =
          types is List &&
          types.isNotEmpty &&
          types.every((t) => ActivityType.allKeySet.contains(t));
      if (!valid) {
        return _error(
          'sport_types needs at least one of ${ActivityType.allKeys.join(', ')}',
          400,
        );
      }
    }
    return null;
  }

  http.Response _handleManagers(
    String method,
    int organizationId,
    int? userId,
  ) {
    final managers = _managers.putIfAbsent(organizationId, () => []);
    http.Response managerList([int status = 200]) => _ok({
      'data': [
        for (final id in managers)
          if (findUser(id) case final user?)
            {
              'id': user['id'],
              'username': user['username'],
              'photo_url': user['photo_url'],
            },
      ],
    }, status);

    if (method == 'GET' && userId == null) return managerList();
    if (userId == null) return _error('Not found', 404);
    if (method == 'POST') {
      if (findUser(userId) == null) return _error('User not found', 404);
      if (managers.contains(userId)) {
        return _error('Already a manager', 409);
      }
      managers.add(userId);
      return managerList(201);
    }
    if (method == 'DELETE') {
      if (!managers.remove(userId)) return _error('Not a manager', 404);
      return managerList();
    }
    return _error('Not found', 404);
  }
}
