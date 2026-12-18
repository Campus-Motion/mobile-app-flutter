import 'dart:convert';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart'
    show debugPrint, kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'api_service.dart';
import 'error_messages.dart';
import '../models/event.dart';
import '../models/fit_import_exception.dart';
import '../models/user.dart';
import '../models/waypoint.dart';

class EventService {
  static final EventService _instance = EventService._internal();
  factory EventService() => _instance;
  EventService._internal();

  final ApiService _apiService = ApiService();

  static const int maxFitBytes = 10 * 1024 * 1024;

  Future<XFile?> pickFitFile() => openFile(
    acceptedTypeGroups: [
      XTypeGroup(
        label: 'FIT activities',
        extensions: const ['fit', 'FIT'],
        uniformTypeIdentifiers:
            !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
            ? const ['public.data']
            : null,
      ),
    ],
    confirmButtonText: 'Choose a .fit file',
  );

  Future<List<Waypoint>> importEventFitFile(int eventId, XFile file) async {
    final filename = file.name.isNotEmpty
        ? file.name
        : file.path.split(RegExp(r'[/\\]')).last;
    if (!filename.toLowerCase().endsWith('.fit')) {
      throw const FitImportException('Please select a .fit file.');
    }
    final length = await file.length();
    if (length > maxFitBytes) {
      throw const FitImportException('The .fit file must not exceed 10 MB.');
    }
    final bytes = await file.readAsBytes();
    return addEventTrack(
      eventId,
      bytes,
      filename: filename.isNotEmpty ? filename : 'event.fit',
    );
  }

  Future<List<Event>> getEvents({
    int? limit,
    String? offset,
    String? after,
    String? before,
    List<int>? organizationIds,
    bool followedOnly = false,
  }) async {
    final params = <String, String>{};
    if (limit != null) params['limit'] = limit.toString();
    if (offset != null) params['offset'] = offset;
    if (after != null) params['after'] = after;
    if (before != null) params['before'] = before;
    if (organizationIds != null) {
      params['organization_ids'] = organizationIds.join(',');
    }
    if (followedOnly) params['followed_only'] = 'true';

    String queryString = '';
    if (params.isNotEmpty) {
      queryString = '?${Uri(queryParameters: params).query}';
    }

    final response = await _apiService.get('/events$queryString');

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      final List<dynamic> list = data['data'] as List? ?? [];
      return list.map((json) => Event.fromJson(json)).toList();
    } else if (response.statusCode == 404) {
      return [];
    } else {
      checkResponse(response, 'load events', 'EventService');
      throw Exception('Failed to load events');
    }
  }

  /// Events the signed-in user joined, from `GET /users/me/events`, ordered
  /// by start time.
  Future<List<Event>> getJoinedEvents({int limit = 100}) async {
    final page = await _getJoinedEventsPage(limit: limit, offset: 0);
    return page.items.map(Event.fromJson).toList();
  }

  /// Fetches every page of events the signed-in user joined from
  /// `GET /users/me/events` for the GDPR data export.
  Future<List<Map<String, dynamic>>> exportJoinedEvents({
    int pageSize = 100,
  }) async {
    final events = <Map<String, dynamic>>[];
    final seenIds = <Object>{};
    var offset = 0;

    while (true) {
      final page = await _getJoinedEventsPage(limit: pageSize, offset: offset);
      for (final item in page.items) {
        final id = item['id'];
        if (id == null || seenIds.add(id)) {
          events.add(item);
        }
      }

      if (!page.hasMore) {
        break;
      }
      if (page.items.isEmpty) {
        throw Exception('Unable to export joined events');
      }
      offset += page.items.length;
    }

    return events;
  }

  Future<({List<Map<String, dynamic>> items, bool hasMore})>
  _getJoinedEventsPage({required int limit, required int offset}) async {
    final query = Uri(
      queryParameters: {
        'limit': limit.clamp(1, 100).toString(),
        'offset': offset.toString(),
      },
    ).query;
    final response = await _apiService.get('/users/me/events?$query');
    if (response.statusCode != 200) {
      throw Exception('Unable to load joined events');
    }

    final decoded = json.decode(response.body);
    final List<dynamic> list;
    var hasMore = false;
    if (decoded is Map) {
      list = decoded['data'] as List? ?? const [];
      final meta = decoded['meta'];
      if (meta is Map) {
        hasMore = meta['has_more'] == true;
      }
    } else if (decoded is List) {
      list = decoded;
    } else {
      list = const [];
    }

    final items = list
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    return (items: items, hasMore: hasMore);
  }

  Future<Event> getEvent(int id) async {
    final response = await _apiService.get('/events/$id');

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      return Event.fromJson(data);
    } else {
      checkResponse(response, 'load the event', 'EventService');
      throw Exception('Failed to load event');
    }
  }

  Future<void> joinEvent(int id) async {
    final response = await _apiService.post('/events/$id/participants', null);

    if (response.statusCode != 201) {
      final message = extractServerErrorMessage(response);
      if (message != null) {
        throw UserFacingException(message);
      }
      debugPrint('[EventService] joinEvent failed (${response.statusCode})');
      throw Exception('Failed to join event');
    }
  }

  Future<void> leaveEvent(int id) async {
    final response = await _apiService.delete('/events/$id/participants');

    if (response.statusCode != 200) {
      throw Exception('Failed to leave event');
    }
  }

  Future<List<User>> getParticipants(int id) async {
    final response = await _apiService.get('/events/$id/participants');

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      final List<dynamic> list = data['data'] as List? ?? [];
      return list.map((json) => User.fromJson(json)).toList();
    } else if (response.statusCode == 404) {
      return [];
    } else {
      checkResponse(response, 'load event participants', 'EventService');
      throw Exception('Failed to load event participants');
    }
  }

  Future<List<Waypoint>> getEventWaypoints(int eventId) async {
    final response = await _apiService.get('/events/$eventId/waypoints');

    if (response.statusCode == 200) {
      final decoded = json.decode(response.body);
      final List<dynamic> list = decoded is List
          ? decoded
          : (decoded is Map && decoded['data'] is List
                ? decoded['data'] as List
                : []);
      return list
          .map((json) => Waypoint.fromJson(json as Map<String, dynamic>))
          .toList();
    } else if (response.statusCode == 404) {
      return [];
    } else {
      throw Exception('Failed to load event waypoints');
    }
  }

  Future<List<Waypoint>> addEventTrack(
    int eventId,
    List<int> bytes, {
    String filename = 'event.fit',
  }) async {
    if (bytes.isEmpty) {
      throw const FitImportException('FIT file cannot be empty.');
    }

    final response = await _apiService.uploadFile(
      '/events/$eventId/import-fit',
      bytes: bytes,
      filename: filename,
      field: 'file',
    );

    if (response.statusCode == 201) {
      final data = json.decode(response.body);
      final List<dynamic> list = data['waypoints'] is List
          ? data['waypoints'] as List
          : [];
      return list
          .map((json) => Waypoint.fromJson(json as Map<String, dynamic>))
          .toList();
    } else {
      debugPrint(
        '[EventService] addEventTrack failed (${response.statusCode})',
      );
      throw Exception('Failed to import event FIT track');
    }
  }
}
