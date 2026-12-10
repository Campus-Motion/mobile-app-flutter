import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile_app/models/activity.dart';
import 'package:mobile_app/models/workout_draft.dart';
import 'package:mobile_app/services/activity_draft_service.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/user_service.dart';

class _FaultySecureStorage extends FlutterSecureStorage {
  final Map<String, String> data = <String, String>{};
  final List<String> deleteAttempts = <String>[];
  String? failReadKey;
  String? failDeleteKey;
  String? failWriteKey;
  bool failAllWrites = false;

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (failReadKey == key) {
      throw PlatformException(code: 'read_failed', message: 'Keystore busy');
    }
    return data[key];
  }

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (failAllWrites || failWriteKey == key) {
      throw PlatformException(code: 'write_failed', message: 'Keystore full');
    }
    if (value == null) {
      data.remove(key);
    } else {
      data[key] = value;
    }
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    deleteAttempts.add(key);
    if (failDeleteKey == key) {
      throw PlatformException(code: 'delete_failed', message: 'Keystore error');
    }
    data.remove(key);
  }
}

void main() {
  final draftService = ActivityDraftService();

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    draftService.setStorageForTesting(const FlutterSecureStorage());
    ApiService.mockMode = false;
    ApiService.onSessionExpired = null;
    await draftService.clearAll();
    await ApiService().clearToken();
    AuthService().clearCurrentUser();
  });

  tearDown(() async {
    draftService.setStorageForTesting(const FlutterSecureStorage());
    await draftService.clearAll();
    ApiService.onSessionExpired = null;
    ApiService.mockMode = false;
    await ApiService().clearToken();
    AuthService().clearCurrentUser();
  });

  group('WorkoutDraft model', () {
    test('round-trips JSON with userId and defaults isPublic to false', () {
      final original = WorkoutDraft(
        userId: 7,
        sportType: 'cycle',
        elapsedSeconds: 325,
        distanceKm: 1.85,
        isSummarizing: true,
        title: 'Afternoon Cycle',
        notes: 'Windy along the lake',
        savedAt: DateTime.utc(2026, 12, 5, 14, 30),
      );

      final parsed = WorkoutDraft.fromJson(original.toJson());

      expect(parsed.userId, 7);
      expect(parsed.sportType, 'cycle');
      expect(parsed.elapsedSeconds, 325);
      expect(parsed.elapsed, const Duration(seconds: 325));
      expect(parsed.distanceKm, 1.85);
      expect(parsed.isSummarizing, isTrue);
      expect(parsed.title, 'Afternoon Cycle');
      expect(parsed.notes, 'Windy along the lake');
      expect(parsed.isPublic, isFalse);
    });

    test('handles missing and negative fields safely', () {
      final parsed = WorkoutDraft.fromJson(<String, dynamic>{
        'elapsed_seconds': -12,
        'distance_km': -3.5,
      });

      expect(parsed.userId, isNull);
      expect(parsed.sportType, 'run');
      expect(parsed.elapsedSeconds, 0);
      expect(parsed.distanceKm, 0.0);
      expect(parsed.isPublic, isFalse);
      expect(parsed.isSummarizing, isFalse);
    });
  });

  group('ActivityDraftService persistence, concurrency and scoping', () {
    test('saves, restores and clears an active workout draft', () async {
      final draft = WorkoutDraft(
        userId: 1,
        sportType: 'hike',
        elapsedSeconds: 610,
        distanceKm: 0.9,
        savedAt: DateTime.utc(2026, 12, 5, 10, 0),
      );

      expect(await draftService.saveDraft(draft), isTrue);
      final restored = await draftService.loadDraft(userId: 1);
      expect(restored, isNotNull);
      expect(restored!.sportType, 'hike');
      expect(restored.elapsedSeconds, 610);
      expect(restored.distanceKm, 0.9);
      expect(restored.isPublic, isFalse);

      expect(await draftService.loadDraft(userId: 2), isNull);

      await draftService.clearDraft();
      expect(await draftService.loadDraft(userId: 1), isNull);
    });

    test(
      'preserves activities enqueued while an earlier upload is in flight',
      () async {
        final first = Activity(
          id: 0,
          title: 'Morning Campus Run',
          type: 'run',
          userId: 1,
          isPublic: false,
          createdAt: DateTime.utc(2026, 12, 5, 8, 0),
        );
        final second = Activity(
          id: 0,
          title: 'Evening Lakefront Cycle',
          type: 'cycle',
          userId: 1,
          isPublic: false,
          createdAt: DateTime.utc(2026, 12, 5, 18, 0),
        );

        await draftService.enqueuePendingActivity(first);

        final firstUploadStarted = Completer<void>();
        final completeFirstUpload = Completer<Activity>();
        final uploadedTitles = <String>[];

        final syncFuture = draftService.syncPendingActivities((activity) async {
          if (activity.title == 'Morning Campus Run') {
            firstUploadStarted.complete();
            final res = await completeFirstUpload.future;
            uploadedTitles.add(res.title);
            return res;
          }
          uploadedTitles.add(activity.title);
          return activity;
        }, userId: 1);

        await firstUploadStarted.future;

        expect(await draftService.enqueuePendingActivity(second), isTrue);
        completeFirstUpload.complete(first);

        final syncedCount = await syncFuture;
        expect(syncedCount, 2);
        expect(uploadedTitles, [
          'Morning Campus Run',
          'Evening Lakefront Cycle',
        ]);
        expect(await draftService.getPendingActivities(userId: 1), isEmpty);
      },
    );

    test(
      'does not overwrite an existing queue when reading the queue fails during enqueue',
      () async {
        final faulty = _FaultySecureStorage();
        draftService.setStorageForTesting(faulty);

        final first = Activity(
          id: 0,
          title: 'Existing Queued Run',
          type: 'run',
          userId: 1,
          isPublic: false,
          createdAt: DateTime.utc(2026, 12, 5, 8, 0),
        );
        expect(await draftService.enqueuePendingActivity(first), isTrue);

        // Simulate a transient storage read failure during the next enqueue.
        faulty.failReadKey = 'workout_local_state';
        final second = Activity(
          id: 0,
          title: 'Second Run During Read Error',
          type: 'run',
          userId: 1,
          isPublic: false,
          createdAt: DateTime.utc(2026, 12, 5, 9, 0),
        );
        expect(await draftService.enqueuePendingActivity(second), isFalse);

        // Once reads recover, the original activity is still intact.
        faulty.failReadKey = null;
        final pending = await draftService.getPendingActivities(userId: 1);
        expect(pending.length, 1);
        expect(pending.first.title, 'Existing Queued Run');
      },
    );

    test(
      'returns false when durable write fails instead of pretending success in memory',
      () async {
        final faulty = _FaultySecureStorage()..failAllWrites = true;
        draftService.setStorageForTesting(faulty);

        final saved = await draftService.enqueuePendingActivity(
          Activity(
            id: 0,
            title: 'Unsaved Run',
            type: 'run',
            userId: 1,
            isPublic: false,
            createdAt: DateTime.utc(2026, 12, 5, 9, 0),
          ),
        );

        expect(saved, isFalse);
        expect(await draftService.getPendingActivities(userId: 1), isEmpty);
      },
    );

    test(
      'isolates drafts and queue across account switches, exports owned local data, and retries failed other-user erasure',
      () async {
        final faulty = _FaultySecureStorage();
        draftService.setStorageForTesting(faulty);

        await draftService.saveDraft(
          WorkoutDraft(
            userId: 1,
            sportType: 'run',
            elapsedSeconds: 90,
            distanceKm: 0.25,
            savedAt: DateTime.utc(2026, 12, 5, 10, 0),
          ),
        );
        await draftService.enqueuePendingActivity(
          Activity(
            id: 0,
            title: 'User One Private Walk',
            type: 'walk',
            userId: 1,
            isPublic: false,
            createdAt: DateTime.utc(2026, 12, 5, 10, 5),
          ),
        );

        final userOneExport = await draftService.exportLocalData(userId: 1);
        expect(userOneExport['workout_draft'], isNotNull);
        expect((userOneExport['pending_activities'] as List).length, 1);

        expect(await draftService.loadDraft(userId: 2), isNull);
        expect(await draftService.getPendingActivities(userId: 2), isEmpty);
        final userTwoExport = await draftService.exportLocalData(userId: 2);
        expect(userTwoExport['workout_draft'], isNull);
        expect(userTwoExport['pending_activities'], isEmpty);

        // Inject delete + overwrite failure for local state when user 2 signs in.
        faulty.failDeleteKey = 'workout_local_state';
        faulty.failWriteKey = 'workout_local_state';
        expect(await draftService.clearOtherUsersData(2), isFalse);
        expect(draftService.hasPendingErasure, isTrue);
        expect(faulty.data['workout_erasure_pending'], 'not:2');

        // Simulate app restart and storage recovery: marker enforces cleanup.
        faulty.failDeleteKey = null;
        faulty.failWriteKey = null;
        draftService.setStorageForTesting(faulty);

        expect(await draftService.loadDraft(userId: 1), isNull);
        expect(faulty.data.containsKey('workout_local_state'), isFalse);
        expect(faulty.data.containsKey('workout_erasure_pending'), isFalse);
      },
    );

    test(
      'aborts in-flight sync without rewriting items when clearAll runs',
      () async {
        await draftService.enqueuePendingActivity(
          Activity(
            id: 0,
            title: 'Dorigny Trail Run',
            type: 'run',
            userId: 1,
            isPublic: false,
            createdAt: DateTime.utc(2026, 12, 5, 9, 0),
          ),
        );

        final gate = Completer<Activity>();
        final syncFuture = draftService.syncPendingActivities(
          (_) => gate.future,
          userId: 1,
        );

        await draftService.clearAll();
        gate.complete(
          Activity(
            id: 55,
            title: 'Dorigny Trail Run',
            type: 'run',
            userId: 1,
            isPublic: false,
            createdAt: DateTime.utc(2026, 12, 5, 9, 0),
          ),
        );

        final synced = await syncFuture;
        expect(synced, 0);
        expect(await draftService.getPendingActivities(userId: 1), isEmpty);
      },
    );
  });

  group('GDPR cleanup on session end and erasure', () {
    Future<void> seedLocalData({int userId = 1}) async {
      await draftService.saveDraft(
        WorkoutDraft(
          userId: userId,
          sportType: 'run',
          elapsedSeconds: 120,
          distanceKm: 0.3,
          savedAt: DateTime.utc(2026, 12, 5, 11, 0),
        ),
      );
      await draftService.enqueuePendingActivity(
        Activity(
          id: 0,
          title: 'Private Campus Walk',
          type: 'walk',
          userId: userId,
          isPublic: false,
          createdAt: DateTime.utc(2026, 12, 5, 11, 5),
        ),
      );
    }

    test('AuthService.logout clears draft and pending queue', () async {
      ApiService.mockMode = true;
      await AuthService().login('robin.doe@epfl.ch', 'password123');
      await seedLocalData();

      await AuthService().logout();

      expect(await draftService.loadDraft(), isNull);
      expect(await draftService.getPendingActivities(), isEmpty);
    });

    test('HTTP 401 in ApiService clears draft and pending queue', () async {
      await ApiService().setToken('expired-jwt-token');
      await seedLocalData();

      final response = await http.runWithClient(
        () => ApiService().get('/users/me'),
        () => MockClient(
          (_) async => http.Response(
            json.encode({'message': 'Unauthorized'}),
            401,
            headers: {'content-type': 'application/json'},
          ),
        ),
      );

      expect(response.statusCode, 401);
      expect(await draftService.loadDraft(), isNull);
      expect(await draftService.getPendingActivities(), isEmpty);
    });

    test(
      'a new setToken during 401 cleanup does not lose drafts written for the new session',
      () async {
        await ApiService().setToken('expired-jwt-token');
        await seedLocalData(userId: 1);

        final responseFuture = http.runWithClient(
          () => ApiService().get('/users/me'),
          () => MockClient(
            (_) async => http.Response(
              json.encode({'message': 'Unauthorized'}),
              401,
              headers: {'content-type': 'application/json'},
            ),
          ),
        );

        await responseFuture;
        await ApiService().setToken('new-session-token');
        await draftService.saveDraft(
          WorkoutDraft(
            userId: 2,
            sportType: 'cycle',
            elapsedSeconds: 45,
            distanceKm: 0.2,
            savedAt: DateTime.utc(2026, 12, 5, 12, 0),
          ),
        );

        final restored = await draftService.loadDraft(userId: 2);
        expect(restored, isNotNull);
        expect(restored!.sportType, 'cycle');
      },
    );

    test('UserService.deleteMe clears draft and pending queue', () async {
      ApiService.mockMode = true;
      await AuthService().login('robin.doe@epfl.ch', 'password123');
      await seedLocalData();

      await UserService().deleteMe();

      expect(await draftService.loadDraft(), isNull);
      expect(await draftService.getPendingActivities(), isEmpty);
    });

    test(
      'clearAll persists restart-safe marker when deletion fails, deleteMe throws LocalDataErasureException, and restart wipes state',
      () async {
        final faulty = _FaultySecureStorage();
        draftService.setStorageForTesting(faulty);
        ApiService.mockMode = true;
        await AuthService().login('robin.doe@epfl.ch', 'password123');
        await seedLocalData();

        faulty.failDeleteKey = 'workout_local_state';
        faulty.failWriteKey = 'workout_local_state';

        await expectLater(
          UserService().deleteMe(),
          throwsA(isA<LocalDataErasureException>()),
        );

        expect(faulty.deleteAttempts, contains('workout_local_state'));
        expect(faulty.data['workout_erasure_pending'], 'all');

        // Simulate app restart after storage recovers: retained state is wiped
        // before any read can return it.
        faulty.failDeleteKey = null;
        faulty.failWriteKey = null;
        draftService.setStorageForTesting(faulty);

        expect(await draftService.loadDraft(userId: 1), isNull);
        expect(await draftService.getPendingActivities(userId: 1), isEmpty);
        expect(faulty.data.containsKey('workout_local_state'), isFalse);
        expect(faulty.data.containsKey('workout_erasure_pending'), isFalse);
      },
    );

    test(
      'rejects new saves while the durable erasure marker cannot be cleared',
      () async {
        final faulty = _FaultySecureStorage();
        faulty.data['workout_erasure_pending'] = 'all';
        faulty.failDeleteKey = 'workout_erasure_pending';
        faulty.failWriteKey = 'workout_erasure_pending';
        draftService.setStorageForTesting(faulty);

        final saved = await draftService.enqueuePendingActivity(
          Activity(
            id: 0,
            title: 'Blocked Until Marker Cleared',
            type: 'run',
            userId: 1,
            isPublic: false,
            createdAt: DateTime.utc(2026, 12, 5, 13, 0),
          ),
        );

        expect(saved, isFalse);
        expect(draftService.hasPendingErasure, isTrue);

        // Once marker deletion succeeds, new saves are accepted again.
        faulty.failDeleteKey = null;
        faulty.failWriteKey = null;
        expect(await draftService.retryPendingErasure(), isTrue);
        expect(draftService.hasPendingErasure, isFalse);
        expect(
          await draftService.enqueuePendingActivity(
            Activity(
              id: 0,
              title: 'Accepted After Marker Cleared',
              type: 'run',
              userId: 1,
              isPublic: false,
              createdAt: DateTime.utc(2026, 12, 5, 13, 5),
            ),
          ),
          isTrue,
        );
      },
    );

    test(
      'rejects new saves when the durable erasure marker cannot be read after restart',
      () async {
        final faulty = _FaultySecureStorage();
        faulty.data['workout_erasure_pending'] = 'all';
        faulty.failReadKey = 'workout_erasure_pending';
        draftService.setStorageForTesting(faulty);

        final saved = await draftService.enqueuePendingActivity(
          Activity(
            id: 0,
            title: 'Blocked While Marker Unreadable',
            type: 'run',
            userId: 1,
            isPublic: false,
            createdAt: DateTime.utc(2026, 12, 5, 14, 0),
          ),
        );

        expect(saved, isFalse);
      },
    );

    test(
      'clearOtherUsersData preserves a pending full erasure marker after restart instead of downgrading it',
      () async {
        final faulty = _FaultySecureStorage();
        faulty.data['workout_local_state'] = json.encode({
          'draft': WorkoutDraft(
            userId: 1,
            sportType: 'run',
            elapsedSeconds: 60,
            distanceKm: 0.2,
            savedAt: DateTime.utc(2026, 12, 5, 15, 0),
          ).toJson(),
          'pending_activities': const [],
        });
        faulty.data['workout_erasure_pending'] = 'all';
        faulty.failDeleteKey = 'workout_local_state';
        faulty.failWriteKey = 'workout_local_state';
        draftService.setStorageForTesting(faulty);

        expect(await draftService.clearOtherUsersData(1), isFalse);
        expect(faulty.data['workout_erasure_pending'], 'all');

        // After storage recovers, full erasure still deletes user 1's draft.
        faulty.failDeleteKey = null;
        faulty.failWriteKey = null;
        expect(await draftService.loadDraft(userId: 1), isNull);
        expect(faulty.data.containsKey('workout_local_state'), isFalse);
      },
    );

    test(
      'retryPendingErasure is a no-op once erasure completed and never deletes a new session workout',
      () async {
        await draftService.saveDraft(
          WorkoutDraft(
            userId: 2,
            sportType: 'cycle',
            elapsedSeconds: 180,
            distanceKm: 1.0,
            savedAt: DateTime.utc(2026, 12, 5, 16, 0),
          ),
        );

        expect(await draftService.retryPendingErasure(), isTrue);
        final restored = await draftService.loadDraft(userId: 2);
        expect(restored, isNotNull);
        expect(restored!.sportType, 'cycle');
      },
    );

    test(
      'exportLocalData throws when reconciliation fails or stored state is malformed',
      () async {
        final faulty = _FaultySecureStorage();
        faulty.data['workout_local_state'] = json.encode({
          'draft': WorkoutDraft(
            userId: 1,
            sportType: 'run',
            elapsedSeconds: 90,
            distanceKm: 0.3,
            savedAt: DateTime.utc(2026, 12, 5, 16, 30),
          ).toJson(),
          'pending_activities': const [],
        });
        faulty.failReadKey = 'workout_erasure_pending';
        draftService.setStorageForTesting(faulty);

        await expectLater(
          draftService.exportLocalData(userId: 1),
          throwsException,
        );

        // Malformed stored payload must also throw rather than returning empty.
        faulty.failReadKey = null;
        faulty.data['workout_local_state'] = '{corrupted json';
        draftService.setStorageForTesting(faulty);

        await expectLater(
          draftService.exportLocalData(userId: 1),
          throwsA(isA<FormatException>()),
        );
      },
    );

    test(
      'clearOtherUsersData keeps owner purge pending when marker read fails and completes on retryPendingErasure',
      () async {
        final faulty = _FaultySecureStorage();
        faulty.data['workout_local_state'] = json.encode({
          'draft': WorkoutDraft(
            userId: 1,
            sportType: 'run',
            elapsedSeconds: 75,
            distanceKm: 0.2,
            savedAt: DateTime.utc(2026, 12, 5, 17, 0),
          ).toJson(),
          'pending_activities': const [],
        });
        faulty.failReadKey = 'workout_erasure_pending';
        draftService.setStorageForTesting(faulty);

        expect(await draftService.clearOtherUsersData(2), isFalse);
        expect(draftService.hasPendingErasure, isTrue);
        // No durable marker written while marker state was unreadable.
        expect(faulty.data.containsKey('workout_erasure_pending'), isFalse);

        // Once reads recover, retryPendingErasure purges user 1's draft.
        faulty.failReadKey = null;
        expect(await draftService.retryPendingErasure(), isTrue);
        expect(draftService.hasPendingErasure, isFalse);
        expect(faulty.data.containsKey('workout_local_state'), isFalse);
      },
    );

    test(
      'conflicting owner erasure scopes escalate to full erasure instead of keeping either owner',
      () async {
        final faulty = _FaultySecureStorage();
        faulty.data['workout_local_state'] = json.encode({
          'draft': WorkoutDraft(
            userId: 2,
            sportType: 'hike',
            elapsedSeconds: 120,
            distanceKm: 0.4,
            savedAt: DateTime.utc(2026, 12, 5, 17, 15),
          ).toJson(),
          'pending_activities': const [],
        });
        // Earlier failed purge targeted everyone except user 1.
        faulty.data['workout_erasure_pending'] = 'not:1';
        draftService.setStorageForTesting(faulty);

        // User 2 signs in: intersection of keep(1) and keep(2) is empty -> wipe all.
        expect(await draftService.clearOtherUsersData(2), isTrue);
        expect(faulty.data.containsKey('workout_local_state'), isFalse);
        expect(faulty.data.containsKey('workout_erasure_pending'), isFalse);
      },
    );

    test(
      'moveDraftToPendingQueue atomically clears draft and queues activity in one write, and preserves draft on write failure',
      () async {
        final faulty = _FaultySecureStorage();
        draftService.setStorageForTesting(faulty);

        await draftService.saveDraft(
          WorkoutDraft(
            userId: 1,
            sportType: 'run',
            elapsedSeconds: 300,
            distanceKm: 0.8,
            savedAt: DateTime.utc(2026, 12, 5, 17, 20),
          ),
        );

        final activity = Activity(
          id: 0,
          title: 'Queued Once Run',
          type: 'run',
          userId: 1,
          isPublic: false,
          createdAt: DateTime.utc(2026, 12, 5, 17, 25),
        );

        // If the single atomic write fails, draft remains intact and queue stays empty.
        faulty.failWriteKey = 'workout_local_state';
        expect(await draftService.moveDraftToPendingQueue(activity), isFalse);
        faulty.failWriteKey = null;
        expect(await draftService.loadDraft(userId: 1), isNotNull);
        expect(await draftService.getPendingActivities(userId: 1), isEmpty);

        // When the atomic write succeeds, draft is cleared and queue has the activity.
        expect(await draftService.moveDraftToPendingQueue(activity), isTrue);
        expect(await draftService.loadDraft(userId: 1), isNull);
        final queued = await draftService.getPendingActivities(userId: 1);
        expect(queued.length, 1);
        expect(queued.first.title, 'Queued Once Run');
      },
    );

    test(
      'stale AuthService.logout does not clear workouts or token of a replacement session',
      () async {
        ApiService.mockMode = false;
        await ApiService().setToken('old-session-token');
        final logoutRequestSent = Completer<void>();
        final releaseLogoutResponse = Completer<void>();

        final logoutFuture = http.runWithClient(
          () => AuthService().logout(),
          () => MockClient((request) async {
            if (request.url.path == '/auth/logout') {
              logoutRequestSent.complete();
              await releaseLogoutResponse.future;
              return http.Response('', 200);
            }
            return http.Response('', 404);
          }),
        );

        await logoutRequestSent.future;

        // A replacement session starts while the old logout request is still pending.
        await ApiService().setToken('new-session-token');
        await draftService.saveDraft(
          WorkoutDraft(
            userId: 2,
            sportType: 'swim',
            elapsedSeconds: 240,
            distanceKm: 0.5,
            savedAt: DateTime.utc(2026, 12, 5, 17, 45),
          ),
        );

        releaseLogoutResponse.complete();
        await logoutFuture;

        expect(ApiService().token, 'new-session-token');
        final restored = await draftService.loadDraft(userId: 2);
        expect(restored, isNotNull);
        expect(restored!.sportType, 'swim');
      },
    );

    test(
      'a non-network rejection on the head item does not block later queued workouts from syncing',
      () async {
        await draftService.enqueuePendingActivity(
          Activity(
            id: 0,
            title: 'Rejected Workout',
            type: 'run',
            userId: 1,
            isPublic: false,
            createdAt: DateTime.utc(2026, 12, 5, 18, 0),
          ),
        );
        await draftService.enqueuePendingActivity(
          Activity(
            id: 0,
            title: 'Valid Later Workout',
            type: 'cycle',
            userId: 1,
            isPublic: false,
            createdAt: DateTime.utc(2026, 12, 5, 18, 10),
          ),
        );

        final uploadedTitles = <String>[];
        final synced = await draftService.syncPendingActivities((
          activity,
        ) async {
          if (activity.title == 'Rejected Workout') {
            throw Exception('400 validation error');
          }
          uploadedTitles.add(activity.title);
          return activity;
        }, userId: 1);

        expect(synced, 1);
        expect(uploadedTitles, ['Valid Later Workout']);
        expect(draftService.lastSyncHadNonNetworkError, isTrue);
        final remaining = await draftService.getPendingActivities(userId: 1);
        expect(remaining.length, 1);
        expect(remaining.first.title, 'Rejected Workout');
      },
    );
  });

  group('Remembered Record my route position', () {
    test('drops a write from a session that has since ended', () async {
      final generation = draftService.sessionGeneration;
      await draftService.clearAll();

      expect(
        await draftService.saveRecordRoute(
          userId: 1,
          enabled: true,
          sessionGeneration: generation,
        ),
        isFalse,
      );
      expect(await draftService.loadRecordRoute(userId: 1), isNull);

      expect(
        await draftService.saveRecordRoute(
          userId: 1,
          enabled: true,
          sessionGeneration: draftService.sessionGeneration,
        ),
        isTrue,
      );
      expect(await draftService.loadRecordRoute(userId: 1), isTrue);
    });

    test(
      'is stored per user, exported and erased with the workout data',
      () async {
        expect(await draftService.loadRecordRoute(userId: 1), isNull);

        expect(
          await draftService.saveRecordRoute(userId: 1, enabled: true),
          isTrue,
        );
        expect(await draftService.loadRecordRoute(userId: 1), isTrue);
        expect(await draftService.loadRecordRoute(userId: 2), isNull);
        expect(
          (await draftService.exportLocalData(userId: 1))['record_route'],
          isTrue,
        );

        // Clearing the draft keeps the choice.
        await draftService.clearDraft();
        expect(await draftService.loadRecordRoute(userId: 1), isTrue);

        // Another account signing in on this device drops it.
        await draftService.clearOtherUsersData(2);
        expect(await draftService.loadRecordRoute(userId: 1), isNull);

        // Logout and account deletion erase it.
        await draftService.saveRecordRoute(userId: 2, enabled: false);
        expect(await draftService.loadRecordRoute(userId: 2), isFalse);
        await draftService.clearAll();
        expect(await draftService.loadRecordRoute(userId: 2), isNull);
      },
    );
  });
}
