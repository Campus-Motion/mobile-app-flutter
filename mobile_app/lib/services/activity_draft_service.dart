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

class _LocalWorkoutState {
  WorkoutDraft? draft;
  final List<Map<String, dynamic>> pending;

  /// The owner's last "Record my route" switch position, as
  /// `{'user_id': int?, 'enabled': bool}`. Absent until the user first turns
  /// the switch on and sees the route recording notice.
  Map<String, dynamic>? recordRoute;

  _LocalWorkoutState({
    required this.draft,
    required this.pending,
    this.recordRoute,
  });

  bool get isEmpty => draft == null && pending.isEmpty && recordRoute == null;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'draft': ?draft?.toJson(),
    'pending_activities': pending,
    'record_route': ?recordRoute,
  };
}

/// Persists the active workout draft, offline upload queue and remembered
/// "Record my route" switch position atomically under a single platform secure
/// storage key, scoped per user and cleared on logout, HTTP 401 or account
/// deletion.
class ActivityDraftService {
  static final ActivityDraftService _instance =
      ActivityDraftService._internal();
  factory ActivityDraftService() => _instance;
  ActivityDraftService._internal() : _storage = const FlutterSecureStorage();

  static const String _stateKey = 'workout_local_state';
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
  bool _lastSyncHadNonNetworkError = false;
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

  /// Whether the most recent sync pass encountered a non-network upload error
  /// (for example a server rejection), as opposed to being offline.
  bool get lastSyncHadNonNetworkError => _lastSyncHadNonNetworkError;

  @visibleForTesting
  void setStorageForTesting(FlutterSecureStorage storage) {
    _storage = storage;
    _pluginMissing = false;
    _checkedDurableMarker = false;
    _pendingFullErasure = false;
    _pendingEraseOtherThanUserId = null;
    _lastSyncHadNonNetworkError = false;
    _memoryFallback.clear();
  }

  /// Intersects an incoming owner-scoped erasure ("keep only [keepUserId]")
  /// with any already-pending erasure scope. If two different owners are
  /// required, no owner satisfies both scopes, so full erasure is scheduled.
  void _mergePendingOwnerErasure(int keepUserId) {
    if (_pendingFullErasure) return;
    if (_pendingEraseOtherThanUserId != null &&
        _pendingEraseOtherThanUserId != keepUserId) {
      _pendingFullErasure = true;
      _pendingEraseOtherThanUserId = null;
    } else {
      _pendingEraseOtherThanUserId = keepUserId;
    }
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
        _pendingEraseOtherThanUserId = null;
      } else if (marker != null && marker.startsWith(_eraseOtherPrefix)) {
        final parsed = int.tryParse(marker.substring(_eraseOtherPrefix.length));
        if (parsed != null) {
          _mergePendingOwnerErasure(parsed);
        }
      }
    }

    if (_pendingFullErasure) {
      final cleared = await _deleteKeyDurably(_stateKey);
      if (!cleared) {
        await _recordErasureMarker(_eraseAllMarker);
        return false;
      }
      final markerCleared = await _clearErasureMarker();
      if (!markerCleared) {
        await _recordErasureMarker(_eraseAllMarker);
        return false;
      }
      _pendingFullErasure = false;
      _pendingEraseOtherThanUserId = null;
      _checkedDurableMarker = true;
      return true;
    }

    final keepUserId = _pendingEraseOtherThanUserId;
    if (keepUserId != null) {
      final cleared = await _purgeOtherUsersDataLocked(keepUserId);
      if (!cleared) {
        await _recordErasureMarker('$_eraseOtherPrefix$keepUserId');
        return false;
      }
      final markerCleared = await _clearErasureMarker();
      if (!markerCleared) {
        await _recordErasureMarker('$_eraseOtherPrefix$keepUserId');
        return false;
      }
      _pendingEraseOtherThanUserId = null;
      _checkedDurableMarker = true;
    }

    return true;
  }

  /// Reads [key] from storage, returning `null` only when the key is absent or
  /// empty. Throws on real storage read failures so callers never mistake an
  /// unreadable store for an empty one.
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

  /// Reads and validates the single-key local workout state. Throws on storage
  /// errors or malformed payloads so writes never overwrite unreadable records
  /// and GDPR exports never silently omit corrupted data.
  Future<_LocalWorkoutState> _readStateStrict() async {
    final raw = await _readStrict(_stateKey);
    if (raw == null) {
      return _LocalWorkoutState(draft: null, pending: <Map<String, dynamic>>[]);
    }
    final decoded = json.decode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Malformed local workout state.');
    }

    WorkoutDraft? draft;
    final rawDraft = decoded['draft'];
    if (rawDraft != null) {
      if (rawDraft is! Map<String, dynamic>) {
        throw const FormatException('Malformed stored workout draft.');
      }
      draft = WorkoutDraft.fromJson(rawDraft);
    }

    final pending = <Map<String, dynamic>>[];
    final rawPending = decoded['pending_activities'];
    if (rawPending != null) {
      if (rawPending is! List) {
        throw const FormatException('Malformed stored pending activities.');
      }
      for (final entry in rawPending) {
        if (entry is! Map<String, dynamic>) {
          throw const FormatException('Malformed pending activity entry.');
        }
        pending.add(Map<String, dynamic>.from(entry));
      }
    }

    final rawRecordRoute = decoded['record_route'];
    if (rawRecordRoute != null &&
        (rawRecordRoute is! Map<String, dynamic> ||
            rawRecordRoute['enabled'] is! bool)) {
      throw const FormatException('Malformed stored route recording choice.');
    }

    return _LocalWorkoutState(
      draft: draft,
      pending: pending,
      recordRoute: rawRecordRoute as Map<String, dynamic>?,
    );
  }

  Future<bool> _writeState(_LocalWorkoutState state) {
    if (state.isEmpty) {
      return _deleteKeyDurably(_stateKey);
    }
    return _writeStrict(_stateKey, json.encode(state.toJson()));
  }

  Future<bool> saveDraft(WorkoutDraft draft) {
    return _withQueueLock(() async {
      if (!await _reconcilePendingErasure()) return false;
      final _LocalWorkoutState state;
      try {
        state = await _readStateStrict();
      } catch (e) {
        debugPrint(
          '[ActivityDraftService] Aborting draft save after read failure: $e',
        );
        return false;
      }
      state.draft = draft;
      return _writeState(state);
    });
  }

  /// Loads the active workout draft. When [userId] is provided, returns `null`
  /// if the stored draft belongs to a different account or has no owner.
  Future<WorkoutDraft?> loadDraft({int? userId}) {
    return _withQueueLock(() async {
      if (!await _reconcilePendingErasure()) return null;
      try {
        final state = await _readStateStrict();
        final draft = state.draft;
        if (draft == null) return null;
        if (userId != null && draft.userId != userId) {
          return null;
        }
        return draft;
      } catch (e) {
        debugPrint('[ActivityDraftService] Could not load draft: $e');
        return null;
      }
    });
  }

  Future<bool> clearDraft() {
    return _withQueueLock(() async {
      if (!await _reconcilePendingErasure()) return false;
      final _LocalWorkoutState state;
      try {
        state = await _readStateStrict();
      } catch (e) {
        debugPrint('[ActivityDraftService] Could not clear draft: $e');
        return false;
      }
      if (state.draft == null) return true;
      state.draft = null;
      return _writeState(state);
    });
  }

  /// Returns the remembered "Record my route" switch position for [userId],
  /// or `null` when this user has never turned it on, and so has not seen the
  /// route recording notice yet.
  Future<bool?> loadRecordRoute({int? userId}) {
    return _withQueueLock(() async {
      if (!await _reconcilePendingErasure()) return null;
      try {
        final choice = (await _readStateStrict()).recordRoute;
        if (choice == null || !_matchesOwner(choice, userId)) return null;
        return choice['enabled'] as bool;
      } catch (e) {
        debugPrint('[ActivityDraftService] Could not load route choice: $e');
        return null;
      }
    });
  }

  /// Remembers the "Record my route" switch position for [userId]. A stored
  /// position also records that the route recording notice was shown.
  ///
  /// Pass the [sessionGeneration] read when the user made the choice: if the
  /// session ended since (logout, expiry or account deletion), the write is
  /// dropped so it cannot recreate data that erasure just removed.
  Future<bool> saveRecordRoute({
    int? userId,
    required bool enabled,
    int? sessionGeneration,
  }) {
    return _withQueueLock(() async {
      if (sessionGeneration != null && sessionGeneration != _generation) {
        return false;
      }
      if (!await _reconcilePendingErasure()) return false;
      final _LocalWorkoutState state;
      try {
        state = await _readStateStrict();
      } catch (e) {
        debugPrint('[ActivityDraftService] Could not save route choice: $e');
        return false;
      }
      state.recordRoute = <String, dynamic>{
        'user_id': userId,
        'enabled': enabled,
      };
      return _writeState(state);
    });
  }

  bool _matchesOwner(Map<String, dynamic> entry, int? userId) {
    if (userId == null) return true;
    return entry['user_id'] == userId;
  }

  Future<List<Activity>> getPendingActivities({int? userId}) {
    return _withQueueLock(() async {
      if (!await _reconcilePendingErasure()) return <Activity>[];
      try {
        final state = await _readStateStrict();
        return state.pending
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
  /// reading the existing state and writing the updated state both succeed.
  Future<bool> enqueuePendingActivity(Activity activity) {
    return _withQueueLock(() => _enqueueLocked(activity));
  }

  /// Atomically appends [activity] to the offline upload queue and clears the
  /// active draft in one storage write so a crash or I/O error cannot leave a
  /// duplicate draft behind.
  Future<bool> moveDraftToPendingQueue(Activity activity) {
    return _withQueueLock(() => _enqueueLocked(activity, clearDraft: true));
  }

  Future<bool> _enqueueLocked(
    Activity activity, {
    bool clearDraft = false,
  }) async {
    if (!await _reconcilePendingErasure()) return false;
    final _LocalWorkoutState state;
    try {
      state = await _readStateStrict();
    } catch (e) {
      debugPrint(
        '[ActivityDraftService] Aborting enqueue after state read failure: $e',
      );
      return false;
    }
    final localId =
        '${DateTime.now().microsecondsSinceEpoch}-${_nextLocalId++}';
    state.pending.add(<String, dynamic>{
      ...activity.toJson(),
      'local_id': localId,
      'user_id': activity.userId,
      'created_at': activity.createdAt.toUtc().toIso8601String(),
    });
    if (clearDraft) {
      state.draft = null;
    }
    return _writeState(state);
  }

  /// Uploads queued activities for [userId] in FIFO order and returns how many
  /// succeeded. Releases the queue lock during network requests and removes
  /// only the acknowledged entry by `local_id`, preserving concurrent appends
  /// and any active draft. Stops on network errors, and skips past a
  /// non-network failure so one rejected item does not block later workouts.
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
    _lastSyncHadNonNetworkError = false;
    final skippedLocalIds = <String>{};
    int uploaded = 0;

    while (true) {
      if (_generation != startGeneration) break;

      final nextEntry = await _withQueueLock(() async {
        if (!await _reconcilePendingErasure()) return null;
        try {
          final state = await _readStateStrict();
          for (final entry in state.pending) {
            final id = entry['local_id'] as String?;
            if (_matchesOwner(entry, userId) &&
                (id == null || !skippedLocalIds.contains(id))) {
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
            final state = await _readStateStrict();
            final index = localId != null
                ? state.pending.indexWhere((e) => e['local_id'] == localId)
                : state.pending.indexWhere((e) => _matchesOwner(e, userId));
            if (index == -1) return false;
            state.pending.removeAt(index);
            return await _writeState(state);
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
        if (isNetworkError(e)) {
          break;
        }
        debugPrint('[ActivityDraftService] Pending upload rejected: $e');
        _lastSyncHadNonNetworkError = true;
        if (localId == null) {
          break;
        }
        skippedLocalIds.add(localId);
      }
    }
    return uploaded;
  }

  Future<bool> _purgeOtherUsersDataLocked(int currentUserId) async {
    try {
      final state = await _readStateStrict();
      bool changed = false;
      if (state.draft != null && state.draft!.userId != currentUserId) {
        state.draft = null;
        changed = true;
      }
      if (state.recordRoute != null &&
          state.recordRoute!['user_id'] != currentUserId) {
        state.recordRoute = null;
        changed = true;
      }
      final beforeCount = state.pending.length;
      state.pending.removeWhere((entry) => entry['user_id'] != currentUserId);
      if (state.pending.length != beforeCount) {
        changed = true;
      }
      if (!changed) return true;
      return await _writeState(state);
    } catch (e) {
      debugPrint(
        '[ActivityDraftService] Failed checking local workout state during account switch: $e',
      );
      return false;
    }
  }

  /// Removes any locally stored draft or queued activities that belong to a
  /// different account than [currentUserId], preserving data already owned by
  /// [currentUserId]. Combines scopes with any already-pending owner erasure so
  /// conflicting owner erasures escalate to a full wipe, and never overwrites
  /// an unread full-erasure marker.
  Future<bool> clearOtherUsersData(int currentUserId) {
    return _withQueueLock(() async {
      _mergePendingOwnerErasure(currentUserId);
      return _reconcilePendingErasure();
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
  /// GDPR Settings JSON export. Throws if pending erasure reconciliation,
  /// storage reads, or payload parsing fail so Settings never shares an
  /// incomplete export.
  Future<Map<String, dynamic>> exportLocalData({int? userId}) {
    return _withQueueLock(() async {
      if (!await _reconcilePendingErasure()) {
        throw Exception('Unable to read local workout data for export.');
      }
      final state = await _readStateStrict();
      final ownedDraft =
          state.draft != null &&
              (userId == null || state.draft!.userId == userId)
          ? state.draft
          : null;
      final ownedPending = state.pending
          .where((entry) => _matchesOwner(entry, userId))
          .map((entry) {
            final copy = Map<String, dynamic>.from(entry);
            copy.remove('local_id');
            return copy;
          })
          .toList();

      final routeChoice = state.recordRoute;
      return <String, dynamic>{
        'workout_draft': ownedDraft?.toJson(),
        'pending_activities': ownedPending,
        'record_route':
            routeChoice != null && _matchesOwner(routeChoice, userId)
            ? routeChoice['enabled']
            : null,
      };
    });
  }

  /// Removes all locally stored workout drafts and pending offline uploads and
  /// records a restart-safe retry marker if deletion fails. When [throwOnError]
  /// is `true`, throws [LocalDataErasureException] if durable erasure failed.
  Future<bool> clearAll({bool throwOnError = false}) async {
    _generation++;
    final cleared = await _withQueueLock(() async {
      final ok = await _deleteKeyDurably(_stateKey);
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
