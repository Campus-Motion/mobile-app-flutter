import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;
import 'package:flutter/services.dart' show MissingPluginException;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:mobile_app/models/activity.dart';
import 'package:mobile_app/models/workout_draft.dart';
import 'package:mobile_app/services/error_messages.dart';

/// Persists the active workout draft and an offline upload queue in platform
/// secure storage, scoped per user and cleared on logout, HTTP 401 or account
/// deletion.
class ActivityDraftService {
  static final ActivityDraftService _instance =
      ActivityDraftService._internal();
  factory ActivityDraftService() => _instance;
  ActivityDraftService._internal() : _storage = const FlutterSecureStorage();

  @visibleForTesting
  ActivityDraftService.withStorage(FlutterSecureStorage storage)
    : _storage = storage;

  static const String _draftKey = 'workout_active_draft';
  static const String _pendingQueueKey = 'workout_pending_queue';
  static const Duration _storageTimeout = Duration(seconds: 2);

  FlutterSecureStorage _storage;
  final Map<String, String> _memoryFallback = <String, String>{};
  bool _pluginMissing = false;
  bool _pendingDurableErasure = false;
  int _generation = 0;
  int _nextLocalId = 0;
  Future<void>? _activeQueueOp;
  Future<int>? _syncInFlight;

  /// Incremented on every [clearAll] call so in-flight saves can detect that
  /// the session ended while awaiting a network request.
  int get sessionGeneration => _generation;

  @visibleForTesting
  void setStorageForTesting(FlutterSecureStorage storage) {
    _storage = storage;
    _pluginMissing = false;
    _pendingDurableErasure = false;
    _memoryFallback.clear();
  }

  Future<T> _withQueueLock<T>(Future<T> Function() action) async {
    while (_activeQueueOp != null) {
      await _activeQueueOp;
    }
    final done = Completer<void>();
    _activeQueueOp = done.future;
    try {
      return await action();
    } finally {
      _activeQueueOp = null;
      done.complete();
    }
  }

  Future<void> _retryPendingErasureIfNeeded() async {
    if (!_pendingDurableErasure) return;
    final errors = await _deleteDurableKeys();
    if (errors.isEmpty) {
      _pendingDurableErasure = false;
    }
  }

  Future<List<Object>> _deleteDurableKeys() async {
    final errors = <Object>[];
    for (final key in const [_draftKey, _pendingQueueKey]) {
      _memoryFallback.remove(key);
      try {
        await _storage.delete(key: key).timeout(_storageTimeout);
        _pluginMissing = false;
      } on MissingPluginException {
        _pluginMissing = true;
      } catch (e) {
        errors.add(e);
      }
    }
    return errors;
  }

  Future<String?> _read(String key) async {
    await _retryPendingErasureIfNeeded();
    if (_pendingDurableErasure) return null;
    if (_pluginMissing) return _memoryFallback[key];
    try {
      final value = await _storage.read(key: key).timeout(_storageTimeout);
      if (value != null) {
        _memoryFallback[key] = value;
      } else {
        _memoryFallback.remove(key);
      }
      return value;
    } on MissingPluginException {
      _pluginMissing = true;
      return _memoryFallback[key];
    } catch (e) {
      debugPrint('[ActivityDraftService] Storage read failed for $key: $e');
      return null;
    }
  }

  /// Writes [value] to secure storage. Returns `true` when durably persisted
  /// (or stored in memory when running in a test environment with no plugin).
  /// Returns `false` if durable storage fails with a platform or timeout error.
  Future<bool> _write(String key, String value) async {
    await _retryPendingErasureIfNeeded();
    if (_pendingDurableErasure) return false;
    if (_pluginMissing) {
      _memoryFallback[key] = value;
      return true;
    }
    try {
      await _storage.write(key: key, value: value).timeout(_storageTimeout);
      _memoryFallback[key] = value;
      return true;
    } on MissingPluginException {
      _pluginMissing = true;
      _memoryFallback[key] = value;
      return true;
    } catch (e) {
      debugPrint('[ActivityDraftService] Storage write failed for $key: $e');
      return false;
    }
  }

  Future<bool> _delete(String key) async {
    _memoryFallback.remove(key);
    if (_pluginMissing) return true;
    try {
      await _storage.delete(key: key).timeout(_storageTimeout);
      return true;
    } on MissingPluginException {
      _pluginMissing = true;
      return true;
    } catch (e) {
      debugPrint('[ActivityDraftService] Storage delete failed for $key: $e');
      return false;
    }
  }

  Future<bool> saveDraft(WorkoutDraft draft) {
    return _write(_draftKey, json.encode(draft.toJson()));
  }

  /// Loads the active workout draft. When [userId] is provided, returns `null`
  /// if the stored draft belongs to a different account or has no owner.
  Future<WorkoutDraft?> loadDraft({int? userId}) async {
    final raw = await _read(_draftKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = json.decode(raw);
      if (decoded is Map<String, dynamic>) {
        final draft = WorkoutDraft.fromJson(decoded);
        if (userId != null && draft.userId != userId) {
          return null;
        }
        return draft;
      }
    } catch (e) {
      debugPrint('[ActivityDraftService] Ignoring malformed draft: $e');
    }
    return null;
  }

  Future<bool> clearDraft() => _delete(_draftKey);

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

  Future<bool> _writePendingRaw(List<Map<String, dynamic>> items) async {
    if (items.isEmpty) {
      return _delete(_pendingQueueKey);
    }
    return _write(_pendingQueueKey, json.encode(items));
  }

  bool _matchesOwner(Map<String, dynamic> entry, int? userId) {
    if (userId == null) return true;
    return entry['user_id'] == userId;
  }

  Future<List<Activity>> getPendingActivities({int? userId}) async {
    final rawItems = await _withQueueLock(_readPendingRaw);
    return rawItems
        .where((entry) => _matchesOwner(entry, userId))
        .map(Activity.fromJson)
        .toList();
  }

  /// Appends [activity] to the durable offline queue. Returns `true` only when
  /// the write succeeds. Set [ambiguousUpload] when the original POST timed out
  /// so replay can reconcile against server activities first.
  Future<bool> enqueuePendingActivity(
    Activity activity, {
    bool ambiguousUpload = false,
  }) {
    return _withQueueLock(() async {
      final items = await _readPendingRaw();
      final localId =
          '${DateTime.now().microsecondsSinceEpoch}-${_nextLocalId++}';
      items.add(<String, dynamic>{
        ...activity.toJson(),
        'local_id': localId,
        'user_id': activity.userId,
        'created_at': activity.createdAt.toUtc().toIso8601String(),
        if (ambiguousUpload) 'ambiguous_upload': true,
      });
      return _writePendingRaw(items);
    });
  }

  /// Returns true when [existing] from the server matches a queued [candidate]
  /// recorded within two minutes with identical title, sport, duration and
  /// distance, preventing duplicate creation after an ambiguous timeout.
  static bool matchesUploadedActivity(Activity candidate, Activity existing) {
    if (candidate.userId != 0 &&
        existing.userId != 0 &&
        candidate.userId != existing.userId) {
      return false;
    }
    if (candidate.title != existing.title || candidate.type != existing.type) {
      return false;
    }
    final durationDiff = ((candidate.duration ?? 0) - (existing.duration ?? 0))
        .abs();
    if (durationDiff > 0.05) return false;
    final distanceDiff =
        ((candidate.distanceKm ?? 0) - (existing.distanceKm ?? 0)).abs();
    if (distanceDiff > 0.05) return false;
    final timeDiff = candidate.createdAt.difference(existing.createdAt).abs();
    return timeDiff <= const Duration(minutes: 2);
  }

  /// Uploads queued activities for [userId] in FIFO order and returns how many
  /// succeeded. Releases the queue lock during network requests and removes
  /// only the acknowledged entry by `local_id`, preserving concurrent appends.
  Future<int> syncPendingActivities(
    Future<Activity> Function(Activity activity) upload, {
    int? userId,
    Future<bool> Function(Activity activity)? isAlreadyUploaded,
  }) {
    if (_syncInFlight != null) return _syncInFlight!;
    final future = _runSync(
      upload,
      userId: userId,
      isAlreadyUploaded: isAlreadyUploaded,
    );
    _syncInFlight = future;
    future.whenComplete(() {
      if (identical(_syncInFlight, future)) {
        _syncInFlight = null;
      }
    });
    return future;
  }

  Future<int> _runSync(
    Future<Activity> Function(Activity activity) upload, {
    int? userId,
    Future<bool> Function(Activity activity)? isAlreadyUploaded,
  }) async {
    final startGeneration = _generation;
    int uploaded = 0;

    while (true) {
      if (_generation != startGeneration) break;

      final nextEntry = await _withQueueLock(() async {
        final current = await _readPendingRaw();
        for (final entry in current) {
          if (_matchesOwner(entry, userId)) {
            return Map<String, dynamic>.from(entry);
          }
        }
        return null;
      });

      if (nextEntry == null || _generation != startGeneration) break;

      final localId = nextEntry['local_id'] as String?;
      final ambiguous = nextEntry['ambiguous_upload'] as bool? ?? false;
      final activity = Activity.fromJson(nextEntry);

      try {
        bool alreadyOnServer = false;
        if (ambiguous && isAlreadyUploaded != null) {
          alreadyOnServer = await isAlreadyUploaded(activity);
        }
        if (!alreadyOnServer) {
          await upload(activity);
        }
        if (_generation != startGeneration) break;

        final removed = await _withQueueLock(() async {
          if (_generation != startGeneration) return false;
          final current = await _readPendingRaw();
          final index = localId != null
              ? current.indexWhere((e) => e['local_id'] == localId)
              : current.indexWhere((e) => _matchesOwner(e, userId));
          if (index == -1) return false;
          current.removeAt(index);
          return _writePendingRaw(current);
        });
        if (!removed) break;
        uploaded++;
      } catch (e) {
        if (!isNetworkError(e)) {
          debugPrint('[ActivityDraftService] Pending upload deferred: $e');
        }
        break;
      }
    }
    return uploaded;
  }

  /// Removes any locally stored draft or queued activities that belong to a
  /// different account than [currentUserId].
  Future<void> clearOtherUsersData(int currentUserId) async {
    final draft = await loadDraft();
    if (draft != null && draft.userId != currentUserId) {
      await clearDraft();
    }
    await _withQueueLock(() async {
      final items = await _readPendingRaw();
      final filtered = items
          .where((entry) => entry['user_id'] == currentUserId)
          .toList();
      if (filtered.length != items.length) {
        await _writePendingRaw(filtered);
      }
    });
  }

  /// Returns local draft and pending upload records owned by [userId] for the
  /// GDPR Settings JSON export.
  Future<Map<String, dynamic>> exportLocalData({int? userId}) async {
    final draft = await loadDraft(userId: userId);
    final pendingRaw = await _withQueueLock(_readPendingRaw);
    final ownedPending = pendingRaw
        .where((entry) => _matchesOwner(entry, userId))
        .map((entry) {
          final copy = Map<String, dynamic>.from(entry);
          copy.remove('local_id');
          copy.remove('ambiguous_upload');
          return copy;
        })
        .toList();
    return <String, dynamic>{
      'workout_draft': draft?.toJson(),
      'pending_activities': ownedPending,
    };
  }

  /// Removes all locally stored workout drafts and pending offline uploads.
  /// Always attempts durable deletion of both keys independently. When
  /// [throwOnError] is `true`, throws if any durable deletion fails.
  Future<void> clearAll({bool throwOnError = false}) async {
    _generation++;
    final errors = await _withQueueLock(_deleteDurableKeys);
    if (errors.isNotEmpty) {
      _pendingDurableErasure = true;
      if (throwOnError) {
        throw Exception('Failed to clear locally stored workout data.');
      }
    } else {
      _pendingDurableErasure = false;
    }
  }
}
