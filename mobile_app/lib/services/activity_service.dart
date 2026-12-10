import 'dart:convert';
import 'dart:math' as math;
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart'
    show debugPrint, kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'api_service.dart';
import 'auth_service.dart';
import '../models/activity.dart';
import '../models/activity_type.dart';
import '../models/fit_import_exception.dart';
import '../models/heatmap.dart';
import '../models/waypoint.dart';
import 'fit_decoder.dart';
import 'fit_folder_picker.dart';

class ActivityPage {
  final List<Activity> items;
  final String? nextCursor;
  final bool hasMore;
  final int limit;

  const ActivityPage({
    required this.items,
    this.nextCursor,
    required this.hasMore,
    required this.limit,
  });
}

class FitFolderImportResult {
  final List<Activity> importedActivities;
  final int skippedNonFitCount;
  final int failedFitCount;

  const FitFolderImportResult({
    required this.importedActivities,
    required this.skippedNonFitCount,
    this.failedFitCount = 0,
  });

  int get importedCount => importedActivities.length;
}

class DisciplineSummary {
  final int activityCount;
  final int? gpsActivityCount;
  final double totalDistanceKm;
  final double totalDurationMinutes;
  final (int, int)? elevationGainLoss;
  final List<List<Waypoint>> tracks;
  final double? longestDistanceKm;
  final double? longestDurationMinutes;
  final int? biggestAbsoluteElevationM;

  const DisciplineSummary({
    required this.activityCount,
    this.gpsActivityCount,
    required this.totalDistanceKm,
    required this.totalDurationMinutes,
    required this.elevationGainLoss,
    required this.tracks,
    this.longestDistanceKm,
    this.longestDurationMinutes,
    this.biggestAbsoluteElevationM,
  });

  /// Number of activities with GPS data, preferring the server aggregate over
  /// the bounded list of map tracks loaded locally.
  int get analyzedCount => gpsActivityCount ?? tracks.length;

  DisciplineSummary copyWith({List<List<Waypoint>>? tracks}) {
    return DisciplineSummary(
      activityCount: activityCount,
      gpsActivityCount: gpsActivityCount,
      totalDistanceKm: totalDistanceKm,
      totalDurationMinutes: totalDurationMinutes,
      elevationGainLoss: elevationGainLoss,
      tracks: tracks ?? this.tracks,
      longestDistanceKm: longestDistanceKm,
      longestDurationMinutes: longestDurationMinutes,
      biggestAbsoluteElevationM: biggestAbsoluteElevationM,
    );
  }

  static int? _parseInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.round();
    return int.tryParse(value.toString());
  }

  static double? _parseDouble(dynamic value) {
    if (value == null) return null;
    if (value is double) return value;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString());
  }

  factory DisciplineSummary.fromStatsJson(
    Map<String, dynamic> json, {
    required String sport,
    List<List<Waypoint>> tracks = const [],
  }) {
    final activityType = ActivityType.fromKey(sport);
    final hideElevation =
        activityType == ActivityType.swim || activityType == ActivityType.other;
    final gain = _parseInt(json['total_elevation_gain_m']);
    final loss = _parseInt(json['total_elevation_loss_m']);
    final (int, int)? elevationGainLoss =
        hideElevation || (gain == null && loss == null)
        ? null
        : (gain ?? 0, loss ?? 0);
    return DisciplineSummary(
      activityCount: _parseInt(json['activity_count']) ?? 0,
      gpsActivityCount: _parseInt(json['gps_activity_count']),
      totalDistanceKm: _parseDouble(json['total_distance_km']) ?? 0.0,
      totalDurationMinutes: _parseDouble(json['total_duration_minutes']) ?? 0.0,
      elevationGainLoss: elevationGainLoss,
      tracks: tracks,
      longestDistanceKm: _parseDouble(json['longest_distance_km']),
      longestDurationMinutes: _parseDouble(json['longest_duration_minutes']),
      biggestAbsoluteElevationM: hideElevation
          ? null
          : _parseInt(json['biggest_elevation_m']),
    );
  }

  /// Single source of truth for aggregating [activities] and optional
  /// [waypointsByActivityId] into a [DisciplineSummary], shared by the legacy
  /// 404 fallback and [MockDataService].
  factory DisciplineSummary.fromActivities(
    List<Activity> activities,
    Map<int, List<Waypoint>> waypointsByActivityId, {
    String? sport,
    bool includeTracks = true,
  }) {
    final ActivityType? filterType = sport != null
        ? ActivityType.fromKey(sport)
        : null;
    final hideElevation =
        filterType == ActivityType.swim || filterType == ActivityType.other;

    double totalDistanceKm = 0.0;
    double totalDurationMinutes = 0.0;
    double? longestDistanceKm;
    double? longestDurationMinutes;
    int totalGain = 0;
    int totalLoss = 0;
    bool hasAnyElevation = false;
    int? biggestAbsoluteElevationM;
    int gpsActivityCount = 0;
    final tracks = <List<Waypoint>>[];

    for (final act in activities) {
      final wp = waypointsByActivityId[act.id] ?? const <Waypoint>[];
      final hasGpsTrack =
          wp.length >= 2 ||
          (act.waypointCount != null && act.waypointCount! >= 2);
      if (hasGpsTrack) {
        gpsActivityCount++;
      }
      if (includeTracks && filterType != ActivityType.other && wp.length >= 2) {
        tracks.add(wp);
      }

      double? dur = act.duration;
      if ((dur == null || dur <= 0) && wp.length >= 2) {
        final spanMin =
            wp.last.recordedAt.difference(wp.first.recordedAt).inSeconds / 60.0;
        if (spanMin > 0) dur = spanMin;
      }
      if (dur != null && dur > 0) {
        totalDurationMinutes += dur;
        if (longestDurationMinutes == null || dur > longestDurationMinutes) {
          longestDurationMinutes = dur;
        }
      }

      double? dist = act.distanceKm;
      if (dist == null && wp.length >= 2) {
        dist = Waypoint.trackDistanceKm(wp);
      } else if (dist == null && dur != null && dur > 0) {
        dist = Activity.defaultSpeedKmh(act.type) * (dur / 60.0);
      }
      if (dist != null && dist > 0) {
        totalDistanceKm += dist;
        if (longestDistanceKm == null || dist > longestDistanceKm) {
          longestDistanceKm = dist;
        }
      }

      final rowType = ActivityType.fromKey(act.type);
      if (!hideElevation &&
          rowType != ActivityType.swim &&
          rowType != ActivityType.other) {
        final (int, int)? trackElev =
            (act.elevationGainM != null || act.elevationLossM != null)
            ? (act.elevationGainM ?? 0, act.elevationLossM ?? 0)
            : Waypoint.calculateElevationGainLoss(wp);
        if (trackElev != null) {
          hasAnyElevation = true;
          totalGain += trackElev.$1;
          totalLoss += trackElev.$2;
          final absElev = trackElev.$1 + trackElev.$2;
          if (biggestAbsoluteElevationM == null ||
              absElev > biggestAbsoluteElevationM) {
            biggestAbsoluteElevationM = absElev;
          }
        }
      }
    }

    return DisciplineSummary(
      activityCount: activities.length,
      gpsActivityCount: gpsActivityCount,
      totalDistanceKm: totalDistanceKm,
      totalDurationMinutes: totalDurationMinutes,
      elevationGainLoss: !hideElevation && hasAnyElevation
          ? (totalGain, totalLoss)
          : null,
      tracks: tracks,
      longestDistanceKm: longestDistanceKm,
      longestDurationMinutes: longestDurationMinutes,
      biggestAbsoluteElevationM: biggestAbsoluteElevationM,
    );
  }

  Map<String, dynamic> toStatsJson() => <String, dynamic>{
    'activity_count': activityCount,
    'gps_activity_count': analyzedCount,
    'total_distance_km': totalDistanceKm,
    'total_duration_minutes': totalDurationMinutes,
    'total_elevation_gain_m': elevationGainLoss?.$1,
    'total_elevation_loss_m': elevationGainLoss?.$2,
    'longest_distance_km': longestDistanceKm,
    'longest_duration_minutes': longestDurationMinutes,
    'biggest_elevation_m': biggestAbsoluteElevationM,
  };

  static const DisciplineSummary empty = DisciplineSummary(
    activityCount: 0,
    gpsActivityCount: 0,
    totalDistanceKm: 0.0,
    totalDurationMinutes: 0.0,
    elevationGainLoss: null,
    tracks: [],
  );

  factory DisciplineSummary.fromTracks(
    List<List<Waypoint>> rawTracks, {
    required String sport,
  }) {
    final activityType = ActivityType.fromKey(sport);
    final validTracks = activityType == ActivityType.other
        ? const <List<Waypoint>>[]
        : rawTracks.where((t) => t.length >= 2).toList();
    double distanceKm = 0.0;
    double durationMinutes = 0.0;
    double? longestDistanceKm;
    double? longestDurationMinutes;
    int? biggestAbsoluteElevationM;
    for (final track in rawTracks) {
      if (track.length >= 2) {
        final trackDist = Waypoint.trackDistanceKm(track);
        distanceKm += trackDist;
        if (trackDist > 0 &&
            (longestDistanceKm == null || trackDist > longestDistanceKm)) {
          longestDistanceKm = trackDist;
        }
        final spanMin =
            track.last.recordedAt.difference(track.first.recordedAt).inSeconds /
            60.0;
        if (spanMin > 0) {
          durationMinutes += spanMin;
          if (longestDurationMinutes == null ||
              spanMin > longestDurationMinutes) {
            longestDurationMinutes = spanMin;
          }
        }
        if (activityType != ActivityType.swim &&
            activityType != ActivityType.other) {
          final trackElev = Waypoint.calculateElevationGainLoss(track);
          if (trackElev != null) {
            final absElev = trackElev.$1 + trackElev.$2;
            if (biggestAbsoluteElevationM == null ||
                absElev > biggestAbsoluteElevationM) {
              biggestAbsoluteElevationM = absElev;
            }
          }
        }
      }
    }
    return DisciplineSummary(
      activityCount: rawTracks.length,
      totalDistanceKm: distanceKm,
      totalDurationMinutes: durationMinutes,
      elevationGainLoss: activityType == ActivityType.swim
          ? null
          : Waypoint.calculateTotalElevationGainLoss(rawTracks),
      tracks: validTracks,
      longestDistanceKm: longestDistanceKm,
      longestDurationMinutes: longestDurationMinutes,
      biggestAbsoluteElevationM: biggestAbsoluteElevationM,
    );
  }
}

class ActivityService {
  static final ActivityService _instance = ActivityService._internal();
  factory ActivityService() => _instance;
  ActivityService._internal();

  final ApiService _apiService = ApiService();

  static const int maxFitBytes = 10 * 1024 * 1024;

  bool get canImportFit => !ApiService.mockMode;

  static XTypeGroup fitTypeGroup() => XTypeGroup(
    label: 'FIT activities',
    extensions: const ['fit', 'FIT'],
    mimeTypes: !kIsWeb && defaultTargetPlatform == TargetPlatform.android
        ? const ['application/octet-stream', '*/*']
        : null,
    uniformTypeIdentifiers:
        !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
        ? const ['public.data', 'public.item']
        : null,
  );

  Future<XFile?> pickFitFile() => openFile(
    acceptedTypeGroups: [fitTypeGroup()],
    confirmButtonText: 'Choose a .fit file',
  );

  Future<List<XFile>?> pickFitFolder() => pickFolderFilesPlatform();

  static bool isFitFilename(String nameOrPath) {
    final filename = nameOrPath.split(RegExp(r'[/\\]')).last.trim();
    return filename.toLowerCase().endsWith('.fit');
  }

  Future<FitFolderImportResult> importFitFolder(
    List<XFile> files, {
    String? fallbackType,
    bool isPublic = false,
  }) async {
    final fitFiles = <XFile>[];
    int skippedNonFitCount = 0;

    for (final file in files) {
      final name = file.name.isNotEmpty ? file.name : file.path;
      if (isFitFilename(name)) {
        fitFiles.add(file);
      } else {
        skippedNonFitCount++;
      }
    }

    final imported = <Activity>[];
    int failedFitCount = 0;

    for (final file in fitFiles) {
      try {
        final bytes = await file.readAsBytes();
        final localMeta = FitDecoder.parseMetadata(bytes);
        var activity = await importFitFile(file);

        final activityType = ActivityType.fromKey(activity.type);
        final localType = ActivityType.fromKey(localMeta.sport);
        final resolvedActivityType = activityType != ActivityType.other
            ? activityType
            : (localType != ActivityType.other
                  ? localType
                  : ActivityType.fromKey(fallbackType));
        final resolvedType = resolvedActivityType.key;

        final effectiveStart = localMeta.startTime ?? activity.createdAt;
        const defaultBackendTitles = {
          'Imported FIT activity',
          'Running',
          'Cycling',
          'Walking',
          'Hiking',
          'Swimming',
        };
        final resolvedTitle =
            (activity.title.isNotEmpty &&
                !defaultBackendTitles.contains(activity.title))
            ? activity.title
            : resolvedActivityType.defaultTitle(now: effectiveStart);

        final dur = (activity.duration != null && activity.duration! > 0)
            ? activity.duration
            : localMeta.durationMinutes;
        final dist = (activity.distanceKm != null && activity.distanceKm! > 0)
            ? activity.distanceKm
            : localMeta.distanceKm;

        if (resolvedTitle != activity.title ||
            resolvedType != activity.type ||
            isPublic != activity.isPublic ||
            (dur != null && dur != activity.duration) ||
            (dist != null && dist != activity.distanceKm)) {
          activity = await updateActivity(activity.id, <String, dynamic>{
            'title': resolvedTitle,
            'type': resolvedType,
            'is_public': isPublic,
            'duration': ?dur,
            'distance_km': ?dist,
          });
        }

        imported.add(activity);
      } catch (_) {
        failedFitCount++;
      }
    }

    return FitFolderImportResult(
      importedActivities: imported,
      skippedNonFitCount: skippedNonFitCount,
      failedFitCount: failedFitCount,
    );
  }

  Future<Activity> importFitFile(XFile file) async {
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
    return importFit(
      bytes,
      filename: filename.isNotEmpty ? filename : 'activity.fit',
    );
  }

  Future<Activity> importFit(
    List<int> bytes, {
    String filename = 'activity.fit',
  }) async {
    if (bytes.isEmpty) {
      throw const FitImportException('Choose a nonempty FIT file.');
    }
    if (bytes.length > maxFitBytes) {
      throw const FitImportException(
        'The FIT file must be no larger than 10 MiB.',
      );
    }

    final response = await _apiService.uploadFile(
      '/activities/import-fit',
      bytes: bytes,
      filename: filename,
      field: 'file',
    );

    if (response.statusCode == 201) {
      final data = json.decode(response.body);
      return Activity.fromJson(data as Map<String, dynamic>);
    } else {
      debugPrint('[ActivityService] importFit failed (${response.statusCode})');
      throw FitImportException(switch (response.statusCode) {
        413 => 'This FIT activity exceeds the import limits.',
        400 || 422 =>
          'The file is invalid or has fewer than two supported GPS points.',
        401 => 'Please sign in again before importing.',
        _ => 'Could not import the FIT file. Please try again.',
      });
    }
  }

  Future<List<Map<String, dynamic>>> exportActivities() async {
    final response = await _apiService.get('/activities/export');
    if (response.statusCode != 200) {
      throw Exception('Unable to export activities');
    }
    return (json.decode(response.body) as List).cast<Map<String, dynamic>>();
  }

  Future<HeatmapData?> getHeatmap() async {
    final response = await _apiService.get(
      '/activities/heatmap',
      timeout: const Duration(seconds: 40),
    );
    if (response.statusCode == 204) return null;
    if (response.statusCode != 200) {
      throw Exception('Unable to load your heatmap');
    }
    return HeatmapData.fromJson(
      json.decode(response.body) as Map<String, dynamic>,
    );
  }

  /// Fetches one cursor-paginated page of the signed-in user's own activities
  /// from `GET /users/me/activities`.
  ///
  /// While `Back_End_App#33` is not yet deployed on a live backend, an HTTP 404
  /// on the first page falls back to `GET /activities` filtered strictly to the
  /// signed-in user's own rows so personal screens remain functional and never
  /// mix in other users' public activities.
  Future<ActivityPage> getMyActivitiesPage({
    int limit = 20,
    String? cursor,
    String? type,
    DateTime? after,
    DateTime? before,
    bool? isPublic,
  }) async {
    final effectiveLimit = limit.clamp(1, 100);
    final params = <String, String>{'limit': effectiveLimit.toString()};
    if (cursor != null && cursor.isNotEmpty) params['cursor'] = cursor;
    if (type != null && type.trim().isNotEmpty) params['type'] = type.trim();
    if (after != null) params['after'] = after.toUtc().toIso8601String();
    if (before != null) params['before'] = before.toUtc().toIso8601String();
    if (isPublic != null) params['public'] = isPublic.toString();

    final queryString = '?${Uri(queryParameters: params).query}';
    final response = await _apiService.get('/users/me/activities$queryString');

    if (response.statusCode == 200) {
      final decoded = json.decode(response.body);
      final Map<String, dynamic> body = decoded is Map<String, dynamic>
          ? decoded
          : <String, dynamic>{};
      final List<dynamic> list = body['data'] as List? ?? [];
      final items = list
          .whereType<Map<String, dynamic>>()
          .map(Activity.fromJson)
          .toList();
      final meta = body['meta'] is Map<String, dynamic>
          ? body['meta'] as Map<String, dynamic>
          : const <String, dynamic>{};
      final rawNextCursor = meta['next_cursor'] as String?;
      final hasMore =
          (meta['has_more'] as bool? ?? false) &&
          rawNextCursor != null &&
          rawNextCursor.isNotEmpty;
      final metaLimit = meta['limit'] is int
          ? meta['limit'] as int
          : effectiveLimit;
      return ActivityPage(
        items: items,
        nextCursor: hasMore ? rawNextCursor : null,
        hasMore: hasMore,
        limit: metaLimit,
      );
    }

    if (response.statusCode == 404) {
      if (cursor != null && cursor.isNotEmpty) {
        debugPrint(
          '[ActivityService] getMyActivitiesPage cursor continuation returned 404',
        );
        throw Exception('Failed to load activities');
      }
      return _fallbackLegacyMyActivitiesPage(
        limit: effectiveLimit,
        type: type,
        after: after,
        before: before,
        isPublic: isPublic,
      );
    }

    debugPrint(
      '[ActivityService] getMyActivitiesPage failed (${response.statusCode})',
    );
    throw Exception('Failed to load activities');
  }

  Future<ActivityPage> _fallbackLegacyMyActivitiesPage({
    required int limit,
    String? type,
    DateTime? after,
    DateTime? before,
    bool? isPublic,
  }) async {
    int? currentUserId = AuthService().currentUser?.id;
    if (currentUserId == null && _apiService.isAuthenticated) {
      final profile = await AuthService().getProfile();
      currentUserId = profile?.id;
    }
    if (currentUserId == null) {
      throw Exception('Failed to load activities');
    }

    final legacy = await getActivities(
      limit: 100,
      type: type,
      public: isPublic,
    );
    final afterUtc = after?.toUtc();
    final beforeUtc = before?.toUtc();

    final owned =
        legacy.where((activity) {
          if (activity.userId != currentUserId) {
            return false;
          }
          final dateUtc = activity.effectiveDate.toUtc();
          if (afterUtc != null && dateUtc.isBefore(afterUtc)) return false;
          if (beforeUtc != null && dateUtc.isAfter(beforeUtc)) return false;
          return true;
        }).toList()..sort((a, b) {
          final dateCmp = b.effectiveDate.toUtc().compareTo(
            a.effectiveDate.toUtc(),
          );
          return dateCmp != 0 ? dateCmp : b.id.compareTo(a.id);
        });

    // The legacy endpoint has no keyset cursor. Return all owned rows so none
    // are hidden behind a missing "Load more" footer.
    return ActivityPage(items: owned, hasMore: false, limit: owned.length);
  }

  Future<List<Activity>> getActivities({
    int? limit,
    int? cursor,
    String? type,
    bool? public,
  }) async {
    final params = <String, String>{};
    if (limit != null) params['limit'] = limit.toString();
    if (cursor != null) params['cursor'] = cursor.toString();
    if (type != null) params['type'] = type;
    if (public != null) params['public'] = public.toString();

    String queryString = '';
    if (params.isNotEmpty) {
      queryString = '?${Uri(queryParameters: params).query}';
    }

    final response = await _apiService.get('/activities$queryString');

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      final List<dynamic> list = data['data'] as List? ?? [];
      return list.map((json) => Activity.fromJson(json)).toList();
    } else if (response.statusCode == 404) {
      return [];
    } else {
      throw Exception('Failed to load activities');
    }
  }

  Future<Activity> getActivity(int id) async {
    final response = await _apiService.get('/activities/$id');

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      return Activity.fromJson(data);
    } else {
      throw Exception('Failed to load activity');
    }
  }

  Future<Activity> createActivity(Activity activity) async {
    final response = await _apiService.post('/activities', activity.toJson());

    if (response.statusCode == 201) {
      final data = json.decode(response.body);
      return Activity.fromJson(data);
    } else {
      debugPrint(
        '[ActivityService] createActivity failed (${response.statusCode})',
      );
      throw Exception('Failed to create activity');
    }
  }

  Future<Activity> attachFitFile(int activityId, XFile file) async {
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
    final meta = FitDecoder.parseMetadata(bytes);

    final response = await _apiService.uploadFile(
      '/activities/$activityId/fit',
      bytes: bytes,
      filename: filename.isNotEmpty ? filename : 'track.fit',
      field: 'file',
    );

    if (response.statusCode == 200 || response.statusCode == 201) {
      final data = json.decode(response.body);
      return Activity.fromJson(data as Map<String, dynamic>);
    } else {
      if (meta.waypoints.isNotEmpty) {
        await addWaypoints(activityId, meta.waypoints);
      }
      final updateBody = <String, dynamic>{
        'has_fit': true,
        if (meta.durationMinutes != null && meta.durationMinutes! > 0)
          'duration': meta.durationMinutes,
        if (meta.distanceKm != null && meta.distanceKm! > 0)
          'distance_km': meta.distanceKm,
        if (ActivityType.fromKey(meta.sport) != ActivityType.other)
          'type': ActivityType.normalizeKey(meta.sport),
      };
      return updateActivity(activityId, updateBody);
    }
  }

  /// The API rejects JSON bodies over 100 kB (about 750 waypoints), so
  /// waypoints are sent in batches of this size.
  static const int waypointBatchSize = 500;

  Future<void> addWaypoints(
    int activityId,
    List<Map<String, dynamic>> waypoints,
  ) async {
    for (var i = 0; i < waypoints.length; i += waypointBatchSize) {
      final batch = waypoints.sublist(
        i,
        math.min(i + waypointBatchSize, waypoints.length),
      );
      final response = await _apiService.post(
        '/activities/$activityId/waypoints',
        {'waypoints': batch},
      );
      if (response.statusCode != 200 && response.statusCode != 201) {
        throw Exception('Failed to add waypoints');
      }
    }
  }

  /// Uploads a route recorded on the device. The API accepts only the
  /// waypoint fields, so the local id is left out.
  Future<void> addRecordedRoute(int activityId, List<Waypoint> route) =>
      addWaypoints(activityId, [
        for (final point in route) point.toJson()..remove('id'),
      ]);

  Future<Activity> updateActivity(int id, Map<String, dynamic> body) async {
    final response = await _apiService.put('/activities/$id', body);

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      return Activity.fromJson(data);
    } else {
      throw Exception('Failed to update activity');
    }
  }

  Future<void> deleteActivity(int id) async {
    final response = await _apiService.delete('/activities/$id');

    if (response.statusCode != 200) {
      throw Exception('Failed to delete activity');
    }
  }

  Future<List<Waypoint>> getWaypoints(int activityId) async {
    final response = await _apiService.get('/activities/$activityId/waypoints');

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
      throw Exception('Failed to load waypoints');
    }
  }

  /// Maximum number of recent GPS activities whose tracks are fetched to draw
  /// a discipline map overlay, matching the server heatmap cap of 20 routes.
  static const int maxHeatmapTrackActivities = 20;

  /// Maximum legacy activities scanned during the temporary HTTP 404 fallback
  /// (before `Back_End_App#34` is deployed), matching the pre-#175 cap of 200.
  static const int _maxLegacyFallbackActivities = 200;

  /// Maximum activity metadata pages (100 rows each) scanned while searching
  /// for up to [maxHeatmapTrackActivities] GPS tracks, keeping worst-case scan
  /// volume bounded to 200 rows (matching the pre-#175 budget).
  static const int _maxTrackMetadataScanPages = 2;

  static bool _isKnownGpsActivity(Activity activity) =>
      activity.hasFit ||
      (activity.waypointCount != null && activity.waypointCount! >= 2);

  static bool _couldHaveWaypoints(Activity activity) {
    if (activity.waypointCount != null) {
      return activity.waypointCount! >= 2;
    }
    return true;
  }

  static bool _needsWaypointsForStats(
    Activity activity,
    ActivityType activityType,
  ) {
    if (activityType == ActivityType.other) return false;
    if (activity.waypointCount == null) return true;
    if (activity.waypointCount! < 2) return false;
    final missingDuration =
        activity.duration == null || activity.duration! <= 0;
    if (activityType == ActivityType.swim) {
      return missingDuration || activity.distanceKm == null;
    }
    return missingDuration ||
        activity.distanceKm == null ||
        (activity.elevationGainM == null && activity.elevationLossM == null);
  }

  Future<Map<int, List<Waypoint>>> _fetchWaypointsBatched(
    List<Activity> activities,
  ) async {
    final result = <int, List<Waypoint>>{};
    for (int i = 0; i < activities.length; i += maxHeatmapTrackActivities) {
      final end = (i + maxHeatmapTrackActivities < activities.length)
          ? i + maxHeatmapTrackActivities
          : activities.length;
      final batch = activities.sublist(i, end);
      final fetched = await Future.wait(
        batch.map((activity) => getWaypoints(activity.id)),
      );
      for (int j = 0; j < batch.length; j++) {
        result[batch[j].id] = fetched[j];
      }
    }
    return result;
  }

  Future<({DisciplineSummary? summary, bool notFound})>
  _fetchDisciplineStatsRaw(
    String normalizedSport, {
    DateTime? after,
    DateTime? before,
  }) async {
    final params = <String, String>{'type': normalizedSport};
    if (after != null) params['after'] = after.toUtc().toIso8601String();
    if (before != null) params['before'] = before.toUtc().toIso8601String();
    final queryString = '?${Uri(queryParameters: params).query}';
    final response = await _apiService.get(
      '/users/me/activities/stats$queryString',
    );

    if (response.statusCode == 200) {
      final decoded = json.decode(response.body);
      final map = decoded is Map<String, dynamic>
          ? decoded
          : const <String, dynamic>{};
      return (
        summary: DisciplineSummary.fromStatsJson(map, sport: normalizedSport),
        notFound: false,
      );
    }

    if (response.statusCode == 404) {
      return (summary: null, notFound: true);
    }

    debugPrint(
      '[ActivityService] getDisciplineStats failed (${response.statusCode})',
    );
    throw Exception('Failed to load discipline statistics');
  }

  /// Loads aggregated discipline statistics from
  /// `GET /users/me/activities/stats?type=<sport>` in a single request without
  /// downloading waypoints.
  ///
  /// While `Back_End_App#34` is not yet deployed on a live backend, an HTTP 404
  /// falls back to computing stats from the user's own activities with a
  /// bounded waypoint fetch cap.
  Future<DisciplineSummary> getDisciplineStats(
    String sport, {
    DateTime? after,
    DateTime? before,
  }) async {
    final normalizedSport = ActivityType.fromKey(sport).key;
    final result = await _fetchDisciplineStatsRaw(
      normalizedSport,
      after: after,
      before: before,
    );
    if (!result.notFound) {
      return result.summary!;
    }
    return _fallbackLegacyDisciplineSummary(
      normalizedSport,
      after: after,
      before: before,
      includeTracks: false,
      maxTrackCount: maxHeatmapTrackActivities,
    );
  }

  /// Loads aggregated discipline statistics from `GET /users/me/activities/stats`
  /// and, when [includeTracks] is true and the discipline has GPS activities,
  /// fetches up to [maxTrackCount] recent GPS tracks for the map overlay.
  Future<DisciplineSummary> getDisciplineSummary(
    String sport, {
    bool includeTracks = true,
    int maxTrackCount = maxHeatmapTrackActivities,
  }) async {
    final activityType = ActivityType.fromKey(sport);
    final normalizedSport = activityType.key;

    final result = await _fetchDisciplineStatsRaw(normalizedSport);
    if (!result.notFound) {
      final stats = result.summary!;
      if (!includeTracks ||
          activityType == ActivityType.other ||
          stats.analyzedCount == 0) {
        return stats;
      }
      final tracks = await getDisciplineTracks(
        normalizedSport,
        limit: maxTrackCount,
      );
      return stats.copyWith(tracks: tracks);
    }

    return _fallbackLegacyDisciplineSummary(
      normalizedSport,
      includeTracks: includeTracks,
      maxTrackCount: maxTrackCount,
    );
  }

  /// Temporary compatibility fallback used only when a live backend has not yet
  /// deployed `GET /users/me/activities/stats` (`Back_End_App#34`) and returns
  /// HTTP 404.
  ///
  /// Aggregates up to [_maxLegacyFallbackActivities] (200) owned activities
  /// (matching the pre-#175 workload budget) and batches waypoint fetches by
  /// [maxHeatmapTrackActivities] (20) for legacy rows missing precomputed
  /// summary metrics.
  Future<DisciplineSummary> _fallbackLegacyDisciplineSummary(
    String normalizedSport, {
    DateTime? after,
    DateTime? before,
    required bool includeTracks,
    required int maxTrackCount,
  }) async {
    final activityType = ActivityType.fromKey(normalizedSport);
    final matchingActivities = <Activity>[];
    final seenIds = <int>{};
    String? cursor;
    while (matchingActivities.length < _maxLegacyFallbackActivities) {
      final remaining =
          _maxLegacyFallbackActivities - matchingActivities.length;
      final page = await getMyActivitiesPage(
        limit: remaining < 100 ? remaining : 100,
        cursor: cursor,
        type: normalizedSport,
        after: after,
        before: before,
      );
      for (final activity in page.items) {
        if (ActivityType.fromKey(activity.type) == activityType &&
            seenIds.add(activity.id)) {
          matchingActivities.add(activity);
          if (matchingActivities.length >= _maxLegacyFallbackActivities) break;
        }
      }
      if (!page.hasMore ||
          page.nextCursor == null ||
          page.nextCursor == cursor) {
        break;
      }
      cursor = page.nextCursor;
    }

    final boundedCap = maxTrackCount.clamp(0, maxHeatmapTrackActivities);
    final waypointTargets = <Activity>[];
    if (activityType != ActivityType.other) {
      int trackCandidatesAdded = 0;
      for (final activity in matchingActivities) {
        if (!_couldHaveWaypoints(activity)) continue;
        final neededForTrack =
            includeTracks && trackCandidatesAdded < boundedCap;
        final neededForStats = _needsWaypointsForStats(activity, activityType);
        if (neededForTrack || neededForStats) {
          waypointTargets.add(activity);
          if (neededForTrack) trackCandidatesAdded++;
        }
      }
    }

    final waypointsById = await _fetchWaypointsBatched(waypointTargets);
    final summary = DisciplineSummary.fromActivities(
      matchingActivities,
      waypointsById,
      sport: normalizedSport,
      includeTracks: includeTracks,
    );
    if (includeTracks && summary.tracks.length > boundedCap) {
      return summary.copyWith(tracks: summary.tracks.sublist(0, boundedCap));
    }
    return summary;
  }

  /// Fetches up to [limit] recent owned GPS tracks for [sport], skipping
  /// activities known to have no waypoints and following cursors across pages
  /// when recent pages contain only non-GPS workouts.
  Future<List<List<Waypoint>>> getDisciplineTracks(
    String sport, {
    int limit = maxHeatmapTrackActivities,
  }) async {
    final activityType = ActivityType.fromKey(sport);
    if (activityType == ActivityType.other || limit <= 0) {
      return [];
    }

    final normalizedSport = activityType.key;
    final effectiveLimit = limit.clamp(1, maxHeatmapTrackActivities);
    final knownCandidates = <Activity>[];
    final unknownCandidates = <Activity>[];
    final seenIds = <int>{};
    String? cursor;
    int pagesScanned = 0;

    while (knownCandidates.length < effectiveLimit &&
        pagesScanned < _maxTrackMetadataScanPages) {
      pagesScanned++;
      final page = await getMyActivitiesPage(
        limit: 100,
        cursor: cursor,
        type: normalizedSport,
      );
      for (final activity in page.items) {
        if (ActivityType.fromKey(activity.type) != activityType ||
            !seenIds.add(activity.id) ||
            !_couldHaveWaypoints(activity)) {
          continue;
        }
        if (_isKnownGpsActivity(activity)) {
          knownCandidates.add(activity);
          if (knownCandidates.length >= effectiveLimit) break;
        } else if (unknownCandidates.length < effectiveLimit) {
          unknownCandidates.add(activity);
        }
      }
      if (!page.hasMore ||
          page.nextCursor == null ||
          page.nextCursor == cursor) {
        break;
      }
      cursor = page.nextCursor;
    }

    final candidates = <Activity>[
      ...knownCandidates.take(effectiveLimit),
      ...unknownCandidates.take(
        effectiveLimit - knownCandidates.length.clamp(0, effectiveLimit),
      ),
    ];

    if (candidates.isEmpty) {
      return [];
    }

    final waypointsByActivity = await Future.wait(
      candidates.map((activity) => getWaypoints(activity.id)),
    );
    return waypointsByActivity.where((track) => track.length >= 2).toList();
  }
}
