import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;
import 'package:flutter/services.dart' show MissingPluginException;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:mobile_app/models/activity.dart';
import 'package:mobile_app/models/workout_draft.dart';
import 'package:mobile_app/services/error_messages.dart';

/// Thrown when durable erasure of locally stored workout records fails.
class LocalDataErasureException implements Exception {
  const LocalDataErasureException();

  @override
  String toString() => 'Failed to clear locally stored workout data.';
}

/// Persists the active workout draft and an offline upload queue in platform
/// secure storage, scoped per user and cleared on logout, HTTP 401 or account
/// deletion.
class ActivityDraftService {
  static final ActivityDraftService _instance =
      ActivityDraftService._internal();
  factory ActivityDraftService() => _instance;
  ActivityDraftService._internal() : _storage = const FlutterSecureStorage();

  static const String _draftKey = 'workout_active_draft';
  static const String _pendingQueueKey = 'workout_pending_queue';
  static const String _erasureMarkerKey = 'workout_erasure_pending';
  static const String _eraseAllMarker = 'all';
  static const String _eraseOtherPrefix = 'not:';
  static const Duration _storageTimeout = Duration(milliseconds: 500);

  FlutterSecureStorage _storage;
  final Map<String, String> _memoryFallback = <String, String>{};
  bool _pluginMissing = false;
  bool _checkedDurableMarker = false;
  bool _pendingFullErasure = false;
  int? _pendingEraseOtherThanUserId;
  int _generation = 0;
  int _nextLocalId = 0;
  Future<void>? _activeQueueOp;
  Future<int>? _syncInFlight;

  /// Incremented on every [clearAll] call so in-flight saves can detect that
  /// the session ended while awaiting a network request.
  int get sessionGeneration => _generation;

  /// Whether a previous durable local erasure failed and is still pending retry.
  bool get hasPendingErasure =>
      _pendingFullErasure || _pendingEraseOtherThanUserId != null;

  @visibleForTesting
  void setStorageForTesting(FlutterSecureStorage storage) {
    _storage = storage;
    _pluginMissing = false;
    _checkedDurableMarker = false;
    _pendingFullErasure = false;
    _pendingEraseOtherThanUserId = null;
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

  /// Deletes [key] from durable storage. If delete throws a platform error,
  /// falls back to overwriting the key with an empty string so personal data is
  /// still wiped. Returns `true` only when no personal payload remains on disk.
  Future<bool> _deleteKeyDurably(String key) async {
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
      try {
        await _storage.write(key: key, value: '').timeout(_storageTimeout);
        return true;
      } on MissingPluginException {
        _pluginMissing = true;
        return true;
      } catch (overwriteError) {
        debugPrint(
          '[ActivityDraftService] Storage overwrite fallback failed for $key: $overwriteError',
        );
        return false;
      }
    }
  }

  Future<void> _recordErasureMarker(String marker) async {
    _memoryFallback[_erasureMarkerKey] = marker;
    if (_pluginMissing) return;
    try {
      await _storage
          .write(key: _erasureMarkerKey, value: marker)
          .timeout(_storageTimeout);
    } on MissingPluginException {
      _pluginMissing = true;
    } catch (_) {
      // Keep in-memory pending flag even if marker write fails.
    }
  }

  Future<bool> _clearErasureMarker() {
    return _deleteKeyDurably(_erasureMarkerKey);
  }

  Future<bool> _deleteAllDurableKeys() async {
    // Always attempt both deletions independently even if the first fails.
    final draftDeleted = await _deleteKeyDurably(_draftKey);
    final queueDeleted = await _deleteKeyDurably(_pendingQueueKey);
    return draftDeleted && queueDeleted;
  }

  /// Checks both in-memory flags and the restart-safe durable erasure marker,
  /// retrying any previously failed cleanup before allowing reads or writes.
  /// Returns `false` if the durable marker cannot be read or if cleanup
  /// (including clearing the marker) has not completed durably.
  Future<bool> _reconcilePendingErasure() async {
    if (!_checkedDurableMarker) {
      String? marker;
      if (!_pluginMissing) {
        try {
          marker = await _storage
              .read(key: _erasureMarkerKey)
              .timeout(_storageTimeout);
          _checkedDurableMarker = true;
        } on MissingPluginException {
          _pluginMissing = true;
          _checkedDurableMarker = true;
          marker = _memoryFallback[_erasureMarkerKey];
        } catch (e) {
          debugPrint(
            '[ActivityDraftService] Could not read erasure marker: $e',
          );
          return false;
        }
      } else {
        _checkedDurableMarker = true;
        marker = _memoryFallback[_erasureMarkerKey];
      }

      if (marker == _eraseAllMarker) {
        _pendingFullErasure = true;
      } else if (marker != null && marker.startsWith(_eraseOtherPrefix)) {
        final parsed = int.tryParse(marker.substring(_eraseOtherPrefix.length));
        if (parsed != null) {
          _pendingEraseOtherThanUserId ??= parsed;
        }
      }
    }

    if (_pendingFullErasure) {
      final cleared = await _deleteAllDurableKeys();
      if (!cleared) return false;
      final markerCleared = await _clearErasureMarker();
      if (!markerCleared) return false;
      _pendingFullErasure = false;
      _pendingEraseOtherThanUserId = null;
      _checkedDurableMarker = true;
      return true;
    }

    final keepUserId = _pendingEraseOtherThanUserId;
    if (keepUserId != null) {
      final cleared = await _purgeOtherUsersDataLocked(keepUserId);
      if (!cleared) return false;
      final markerCleared = await _clearErasureMarker();
      if (!markerCleared) return false;
      _pendingEraseOtherThanUserId = null;
      _checkedDurableMarker = true;
    }

    return true;
  }

  /// Reads [key] from storage, returning `null` only when the key is absent or
  /// empty. Throws on real storage read failures so callers never mistake an
  /// unreadable queue for an empty one.
  Future<String?> _readStrict(String key) async {
    if (_pluginMissing) {
      final val = _memoryFallback[key];
      return (val == null || val.isEmpty) ? null : val;
    }
    try {
      final value = await _storage.read(key: key).timeout(_storageTimeout);
      if (value != null && value.isNotEmpty) {
        _memoryFallback[key] = value;
        return value;
      }
      _memoryFallback.remove(key);
      return null;
    } on MissingPluginException {
      _pluginMissing = true;
      final val = _memoryFallback[key];
      return (val == null || val.isEmpty) ? null : val;
    }
  }

  /// Writes [value] to secure storage. Returns `true` when durably persisted
  /// (or stored in memory when running in a test environment with no plugin).
  /// Returns `false` if durable storage fails with a platform or timeout error.
  Future<bool> _writeStrict(String key, String value) async {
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

  Future<bool> saveDraft(WorkoutDraft draft) {
    return _withQueueLock(() async {
      if (!await _reconcilePendingErasure()) return false;
      return _writeStrict(_draftKey, json.encode(draft.toJson()));
    });
  }

  /// Loads the active workout draft. When [userId] is provided, returns `null`
  /// if the stored draft belongs to a different account or has no owner.
  Future<WorkoutDraft?> loadDraft({int? userId}) {
    return _withQueueLock(() async {
      if (!await _reconcilePendingErasure()) return null;
      try {
        final raw = await _readStrict(_draftKey);
        if (raw == null) return null;
        final decoded = json.decode(raw);
        if (decoded is Map<String, dynamic>) {
          final draft = WorkoutDraft.fromJson(decoded);
          if (userId != null && draft.userId != userId) {
            return null;
          }
          return draft;
        }
      } catch (e) {
        debugPrint('[ActivityDraftService] Could not load draft: $e');
      }
      return null;
    });
  }

  Future<bool> clearDraft() {
    return _withQueueLock(() => _deleteKeyDurably(_draftKey));
  }

  Future<List<Map<String, dynamic>>> _readPendingRawStrict() async {
    final raw = await _readStrict(_pendingQueueKey);
    if (raw == null) return <Map<String, dynamic>>[];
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

  Future<bool> _writePendingRaw(List<Map<String, dynamic>> items) {
    if (items.isEmpty) {
      return _deleteKeyDurably(_pendingQueueKey);
    }
    return _writeStrict(_pendingQueueKey, json.encode(items));
  }

  bool _matchesOwner(Map<String, dynamic> entry, int? userId) {
    if (userId == null) return true;
    return entry['user_id'] == userId;
  }

  Future<List<Activity>> getPendingActivities({int? userId}) {
    return _withQueueLock(() async {
      if (!await _reconcilePendingErasure()) return <Activity>[];
      try {
        final rawItems = await _readPendingRawStrict();
        return rawItems
            .where((entry) => _matchesOwner(entry, userId))
            .map(Activity.fromJson)
            .toList();
      } catch (e) {
        debugPrint('[ActivityDraftService] Could not read pending queue: $e');
        return <Activity>[];
      }
    });
  }

  /// Appends [activity] to the durable offline queue. Returns `true` only when
  /// reading the existing queue and writing the updated queue both succeed.
  Future<bool> enqueuePendingActivity(Activity activity) {
    return _withQueueLock(() async {
      if (!await _reconcilePendingErasure()) return false;
      final List<Map<String, dynamic>> items;
      try {
        items = await _readPendingRawStrict();
      } catch (e) {
        debugPrint(
          '[ActivityDraftService] Aborting enqueue after queue read failure: $e',
        );
        return false;
      }
      final localId =
          '${DateTime.now().microsecondsSinceEpoch}-${_nextLocalId++}';
      items.add(<String, dynamic>{
        ...activity.toJson(),
        'local_id': localId,
        'user_id': activity.userId,
        'created_at': activity.createdAt.toUtc().toIso8601String(),
      });
      return _writePendingRaw(items);
    });
  }

  /// Uploads queued activities for [userId] in FIFO order and returns how many
  /// succeeded. Releases the queue lock during network requests and removes
  /// only the acknowledged entry by `local_id`, preserving concurrent appends.
  Future<int> syncPendingActivities(
    Future<Activity> Function(Activity activity) upload, {
    int? userId,
  }) {
    if (_syncInFlight != null) return _syncInFlight!;
    final future = _runSync(upload, userId: userId);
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
  }) async {
    final startGeneration = _generation;
    int uploaded = 0;

    while (true) {
      if (_generation != startGeneration) break;

      final nextEntry = await _withQueueLock(() async {
        if (!await _reconcilePendingErasure()) return null;
        try {
          final current = await _readPendingRawStrict();
          for (final entry in current) {
            if (_matchesOwner(entry, userId)) {
              return Map<String, dynamic>.from(entry);
            }
          }
        } catch (e) {
          debugPrint(
            '[ActivityDraftService] Sync skipped after read error: $e',
          );
        }
        return null;
      });

      if (nextEntry == null || _generation != startGeneration) break;

      final localId = nextEntry['local_id'] as String?;
      final activity = Activity.fromJson(nextEntry);

      try {
        if (_generation != startGeneration) break;
        await upload(activity);
        if (_generation != startGeneration) break;

        final removed = await _withQueueLock(() async {
          if (_generation != startGeneration) return false;
          try {
            final current = await _readPendingRawStrict();
            final index = localId != null
                ? current.indexWhere((e) => e['local_id'] == localId)
                : current.indexWhere((e) => _matchesOwner(e, userId));
            if (index == -1) return false;
            current.removeAt(index);
            return await _writePendingRaw(current);
          } catch (e) {
            debugPrint(
              '[ActivityDraftService] Could not remove synced item: $e',
            );
            return false;
          }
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

  Future<bool> _purgeOtherUsersDataLocked(int currentUserId) async {
    bool allCleared = true;

    try {
      final rawDraft = await _readStrict(_draftKey);
      if (rawDraft != null) {
        final decoded = json.decode(rawDraft);
        if (decoded is Map<String, dynamic>) {
          final draft = WorkoutDraft.fromJson(decoded);
          if (draft.userId != currentUserId) {
            if (!await _deleteKeyDurably(_draftKey)) {
              allCleared = false;
            }
          }
        }
      }
    } catch (e) {
      debugPrint(
        '[ActivityDraftService] Failed checking draft during account switch: $e',
      );
      allCleared = false;
    }

    try {
      final items = await _readPendingRawStrict();
      final filtered = items
          .where((entry) => entry['user_id'] == currentUserId)
          .toList();
      if (filtered.length != items.length) {
        if (!await _writePendingRaw(filtered)) {
          allCleared = false;
        }
      }
    } catch (e) {
      debugPrint(
        '[ActivityDraftService] Failed checking queue during account switch: $e',
      );
      allCleared = false;
    }

    return allCleared;
  }

  /// Removes any locally stored draft or queued activities that belong to a
  /// different account than [currentUserId], preserving data already owned by
  /// [currentUserId]. Reconciles any pending full erasure first so an existing
  /// full-erasure marker is never downgraded to an owner-specific marker.
  Future<bool> clearOtherUsersData(int currentUserId) {
    return _withQueueLock(() async {
      if (!await _reconcilePendingErasure()) return false;
      final cleared = await _purgeOtherUsersDataLocked(currentUserId);
      if (!cleared) {
        _pendingEraseOtherThanUserId = currentUserId;
        await _recordErasureMarker('$_eraseOtherPrefix$currentUserId');
        return false;
      }
      if (_pendingEraseOtherThanUserId == currentUserId) {
        final markerCleared = await _clearErasureMarker();
        if (!markerCleared) return false;
        _pendingEraseOtherThanUserId = null;
      }
      return true;
    });
  }

  /// Retries only an already-pending erasure without starting a new unscoped
  /// deletion, so a stale retry action cannot erase workouts saved in a new
  /// session.
  Future<bool> retryPendingErasure() {
    return _withQueueLock(() async {
      if (!hasPendingErasure && _checkedDurableMarker) return true;
      return _reconcilePendingErasure();
    });
  }

  /// Returns local draft and pending upload records owned by [userId] for the
  /// GDPR Settings JSON export.
  Future<Map<String, dynamic>> exportLocalData({int? userId}) {
    return _withQueueLock(() async {
      if (!await _reconcilePendingErasure()) {
        return <String, dynamic>{
          'workout_draft': null,
          'pending_activities': <Map<String, dynamic>>[],
        };
      }
      WorkoutDraft? draft;
      try {
        final rawDraft = await _readStrict(_draftKey);
        if (rawDraft != null) {
          final decoded = json.decode(rawDraft);
          if (decoded is Map<String, dynamic>) {
            final parsed = WorkoutDraft.fromJson(decoded);
            if (userId == null || parsed.userId == userId) {
              draft = parsed;
            }
          }
        }
      } catch (_) {
        draft = null;
      }

      List<Map<String, dynamic>> ownedPending = <Map<String, dynamic>>[];
      try {
        final pendingRaw = await _readPendingRawStrict();
        ownedPending = pendingRaw
            .where((entry) => _matchesOwner(entry, userId))
            .map((entry) {
              final copy = Map<String, dynamic>.from(entry);
              copy.remove('local_id');
              return copy;
            })
            .toList();
      } catch (_) {
        ownedPending = <Map<String, dynamic>>[];
      }

      return <String, dynamic>{
        'workout_draft': draft?.toJson(),
        'pending_activities': ownedPending,
      };
    });
  }

  /// Removes all locally stored workout drafts and pending offline uploads.
  /// Always attempts durable deletion of both keys independently and records a
  /// restart-safe retry marker if deletion fails. When [throwOnError] is
  /// `true`, throws [LocalDataErasureException] if durable erasure failed.
  Future<bool> clearAll({bool throwOnError = false}) async {
    _generation++;
    final cleared = await _withQueueLock(() async {
      final ok = await _deleteAllDurableKeys();
      if (!ok) {
        _pendingFullErasure = true;
        _pendingEraseOtherThanUserId = null;
        await _recordErasureMarker(_eraseAllMarker);
        return false;
      }
      final markerCleared = await _clearErasureMarker();
      if (!markerCleared) {
        _pendingFullErasure = true;
        _pendingEraseOtherThanUserId = null;
        return false;
      }
      _pendingFullErasure = false;
      _pendingEraseOtherThanUserId = null;
      _checkedDurableMarker = true;
      return true;
    });
    if (!cleared && throwOnError) {
      throw const LocalDataErasureException();
    }
    return cleared;
  }
}
