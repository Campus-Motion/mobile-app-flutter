import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:mobile_app/models/activity.dart';
import 'package:mobile_app/models/workout_draft.dart';
import 'package:mobile_app/services/error_messages.dart';

/// Persists the active workout draft and an offline upload queue in platform
/// secure storage, clearing all local records on logout, HTTP 401 or account
/// deletion.
class ActivityDraftService {
  static final ActivityDraftService _instance =
      ActivityDraftService._internal();
  factory ActivityDraftService() => _instance;
  ActivityDraftService._internal();

  static const String _draftKey = 'workout_active_draft';
  static const String _pendingQueueKey = 'workout_pending_queue';
  static const Duration _storageTimeout = Duration(seconds: 2);

  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  final Map<String, String> _memoryFallback = <String, String>{};
  bool _storageUnavailable = false;
  int _generation = 0;
  Future<int>? _syncInFlight;

  Future<String?> _read(String key) async {
    if (_storageUnavailable) return _memoryFallback[key];
    try {
      final value = await _storage.read(key: key).timeout(_storageTimeout);
      if (value != null) {
        _memoryFallback[key] = value;
      } else {
        _memoryFallback.remove(key);
      }
      return value;
    } catch (_) {
      _storageUnavailable = true;
      return _memoryFallback[key];
    }
  }

  Future<void> _write(String key, String value) async {
    _memoryFallback[key] = value;
    if (_storageUnavailable) return;
    try {
      await _storage.write(key: key, value: value).timeout(_storageTimeout);
    } catch (_) {
      // Fall back to in-memory store when platform secure storage is unavailable.
      _storageUnavailable = true;
    }
  }

  Future<void> _delete(String key, {bool probe = false}) async {
    _memoryFallback.remove(key);
    if (_storageUnavailable && !probe) return;
    try {
      await _storage.delete(key: key).timeout(_storageTimeout);
      if (probe) _storageUnavailable = false;
    } catch (_) {
      // Ignore secure storage platform errors when unavailable.
      _storageUnavailable = true;
    }
  }

  Future<void> saveDraft(WorkoutDraft draft) async {
    await _write(_draftKey, json.encode(draft.toJson()));
  }

  Future<WorkoutDraft?> loadDraft() async {
    final raw = await _read(_draftKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = json.decode(raw);
      if (decoded is Map<String, dynamic>) {
        return WorkoutDraft.fromJson(decoded);
      }
    } catch (e) {
      debugPrint('[ActivityDraftService] Ignoring malformed draft: $e');
    }
    return null;
  }

  Future<void> clearDraft() async {
    await _delete(_draftKey);
  }

  Future<List<Map<String, dynamic>>> _readPendingRaw() async {
    final raw = await _read(_pendingQueueKey);
    if (raw == null || raw.isEmpty) return <Map<String, dynamic>>[];
    try {
      final decoded = json.decode(raw);
      if (decoded is List) {
        return decoded.whereType<Map<String, dynamic>>().toList();
      }
    } catch (e) {
      debugPrint('[ActivityDraftService] Ignoring malformed queue: $e');
    }
    return <Map<String, dynamic>>[];
  }

  Future<void> _writePendingRaw(List<Map<String, dynamic>> items) async {
    if (items.isEmpty) {
      await _delete(_pendingQueueKey);
    } else {
      await _write(_pendingQueueKey, json.encode(items));
    }
  }

  Future<List<Activity>> getPendingActivities() async {
    final rawItems = await _readPendingRaw();
    return rawItems.map(Activity.fromJson).toList();
  }

  Future<void> enqueuePendingActivity(Activity activity) async {
    final items = await _readPendingRaw();
    items.add(<String, dynamic>{
      ...activity.toJson(),
      'user_id': activity.userId,
      'created_at': activity.createdAt.toUtc().toIso8601String(),
    });
    await _writePendingRaw(items);
  }

  /// Uploads queued activities in FIFO order and returns how many succeeded.
  /// Stops on the first failure so offline items remain queued for retry.
  Future<int> syncPendingActivities(
    Future<Activity> Function(Activity activity) upload,
  ) {
    if (_syncInFlight != null) return _syncInFlight!;
    final future = _runSync(upload);
    _syncInFlight = future;
    future.whenComplete(() {
      if (identical(_syncInFlight, future)) {
        _syncInFlight = null;
      }
    });
    return future;
  }

  Future<int> _runSync(
    Future<Activity> Function(Activity activity) upload,
  ) async {
    final startGeneration = _generation;
    final remaining = await _readPendingRaw();
    if (remaining.isEmpty || _generation != startGeneration) return 0;

    int uploaded = 0;
    while (remaining.isNotEmpty) {
      if (_generation != startGeneration) break;
      final next = Activity.fromJson(remaining.first);
      try {
        await upload(next);
        if (_generation != startGeneration) break;
        remaining.removeAt(0);
        uploaded++;
        await _writePendingRaw(remaining);
      } catch (e) {
        if (!isNetworkError(e)) {
          debugPrint('[ActivityDraftService] Pending upload deferred: $e');
        }
        break;
      }
    }
    return uploaded;
  }

  /// Removes all locally stored workout drafts and pending offline uploads.
  Future<void> clearAll() async {
    _generation++;
    await _delete(_draftKey, probe: true);
    await _delete(_pendingQueueKey);
  }
}
