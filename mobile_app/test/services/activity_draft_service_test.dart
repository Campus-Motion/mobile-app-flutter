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
  String? failDeleteKey;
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
    if (failAllWrites) {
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

      // Another account cannot see this draft.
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

        // Enqueue a second workout while the first upload is still awaiting the server.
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
      'reconciles ambiguous timeout uploads before replaying so no duplicate is created',
      () async {
        final recordedAt = DateTime.utc(2026, 12, 5, 12, 0);
        final candidate = Activity(
          id: 0,
          title: 'Ambiguous Timeout Run',
          type: 'run',
          userId: 1,
          isPublic: false,
          createdAt: recordedAt,
          duration: 30.0,
          distanceKm: 5.0,
        );

        await draftService.enqueuePendingActivity(
          candidate,
          ambiguousUpload: true,
        );

        var postCalls = 0;
        final synced = await draftService.syncPendingActivities(
          (activity) async {
            postCalls++;
            return activity;
          },
          userId: 1,
          isAlreadyUploaded: (activity) async =>
              ActivityDraftService.matchesUploadedActivity(
                activity,
                Activity(
                  id: 42,
                  title: 'Ambiguous Timeout Run',
                  type: 'run',
                  userId: 1,
                  isPublic: false,
                  createdAt: recordedAt.add(const Duration(seconds: 20)),
                  duration: 30.0,
                  distanceKm: 5.0,
                ),
              ),
        );

        expect(synced, 1);
        expect(postCalls, 0);
        expect(await draftService.getPendingActivities(userId: 1), isEmpty);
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
      'isolates drafts and queue across account switches and exports owned local data',
      () async {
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

        // User 1 sees their local records in Settings export.
        final userOneExport = await draftService.exportLocalData(userId: 1);
        expect(userOneExport['workout_draft'], isNotNull);
        expect((userOneExport['pending_activities'] as List).length, 1);

        // User 2 sees none of User 1's records.
        expect(await draftService.loadDraft(userId: 2), isNull);
        expect(await draftService.getPendingActivities(userId: 2), isEmpty);
        final userTwoExport = await draftService.exportLocalData(userId: 2);
        expect(userTwoExport['workout_draft'], isNull);
        expect(userTwoExport['pending_activities'], isEmpty);

        // Switching accounts clears the previous account's data.
        await draftService.clearOtherUsersData(2);
        expect(await draftService.loadDraft(userId: 1), isNull);
        expect(await draftService.getPendingActivities(userId: 1), isEmpty);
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
      'clearAll still attempts queue deletion when draft deletion fails and deleteMe surfaces erasure failure',
      () async {
        final faulty = _FaultySecureStorage();
        draftService.setStorageForTesting(faulty);
        ApiService.mockMode = true;
        await AuthService().login('robin.doe@epfl.ch', 'password123');
        await seedLocalData();

        faulty.failDeleteKey = 'workout_active_draft';

        await expectLater(UserService().deleteMe(), throwsException);

        // Both keys were attempted despite the first key failing.
        expect(
          faulty.deleteAttempts,
          containsAll(['workout_active_draft', 'workout_pending_queue']),
        );
        expect(faulty.data.containsKey('workout_pending_queue'), isFalse);
        // Retained draft is not exposed back to in-process readers while erasure is pending.
        expect(await draftService.loadDraft(userId: 1), isNull);
      },
    );
  });
}
