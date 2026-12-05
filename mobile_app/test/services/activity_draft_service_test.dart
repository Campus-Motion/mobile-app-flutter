import 'dart:async';
import 'dart:convert';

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

void main() {
  final draftService = ActivityDraftService();

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    ApiService.mockMode = false;
    ApiService.onSessionExpired = null;
    await draftService.clearAll();
    await ApiService().clearToken();
    AuthService().clearCurrentUser();
  });

  tearDown(() async {
    await draftService.clearAll();
    ApiService.onSessionExpired = null;
    ApiService.mockMode = false;
    await ApiService().clearToken();
    AuthService().clearCurrentUser();
  });

  group('WorkoutDraft model', () {
    test('round-trips JSON and defaults isPublic to false', () {
      final original = WorkoutDraft(
        sportType: 'cycle',
        elapsedSeconds: 325,
        distanceKm: 1.85,
        isSummarizing: true,
        title: 'Afternoon Cycle',
        notes: 'Windy along the lake',
        savedAt: DateTime.utc(2026, 12, 5, 14, 30),
      );

      final parsed = WorkoutDraft.fromJson(original.toJson());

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

      expect(parsed.sportType, 'run');
      expect(parsed.elapsedSeconds, 0);
      expect(parsed.distanceKm, 0.0);
      expect(parsed.isPublic, isFalse);
      expect(parsed.isSummarizing, isFalse);
    });
  });

  group('ActivityDraftService persistence and sync', () {
    test('saves, restores and clears an active workout draft', () async {
      final draft = WorkoutDraft(
        sportType: 'hike',
        elapsedSeconds: 610,
        distanceKm: 0.9,
        savedAt: DateTime.utc(2026, 12, 5, 10, 0),
      );

      await draftService.saveDraft(draft);
      final restored = await draftService.loadDraft();
      expect(restored, isNotNull);
      expect(restored!.sportType, 'hike');
      expect(restored.elapsedSeconds, 610);
      expect(restored.distanceKm, 0.9);
      expect(restored.isPublic, isFalse);

      await draftService.clearDraft();
      expect(await draftService.loadDraft(), isNull);
    });

    test(
      'queues pending activities, preserves remaining items on network error and uploads FIFO once online',
      () async {
        final first = Activity(
          id: 0,
          title: 'Morning Campus Run',
          type: 'run',
          userId: 1,
          isPublic: false,
          createdAt: DateTime.utc(2026, 12, 5, 8, 0),
          duration: 25.0,
          distanceKm: 4.5,
        );
        final second = Activity(
          id: 0,
          title: 'Evening Lakefront Cycle',
          type: 'cycle',
          userId: 1,
          isPublic: false,
          createdAt: DateTime.utc(2026, 12, 5, 18, 0),
          duration: 40.0,
          distanceKm: 13.0,
        );

        await draftService.enqueuePendingActivity(first);
        await draftService.enqueuePendingActivity(second);
        expect((await draftService.getPendingActivities()).length, 2);

        final uploadedTitles = <String>[];
        var attempts = 0;

        // First item succeeds, second fails with a network timeout.
        final firstSync = await draftService.syncPendingActivities((
          activity,
        ) async {
          attempts++;
          if (attempts == 2) {
            throw TimeoutException('offline');
          }
          uploadedTitles.add(activity.title);
          return activity;
        });

        expect(firstSync, 1);
        expect(uploadedTitles, ['Morning Campus Run']);
        final remainingAfterPartial = await draftService.getPendingActivities();
        expect(remainingAfterPartial.length, 1);
        expect(remainingAfterPartial.first.title, 'Evening Lakefront Cycle');
        expect(remainingAfterPartial.first.isPublic, isFalse);

        // Retry once back online uploads the second item without duplicating the first.
        final secondSync = await draftService.syncPendingActivities((
          activity,
        ) async {
          uploadedTitles.add(activity.title);
          return activity;
        });

        expect(secondSync, 1);
        expect(uploadedTitles, [
          'Morning Campus Run',
          'Evening Lakefront Cycle',
        ]);
        expect(await draftService.getPendingActivities(), isEmpty);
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
        expect(await draftService.getPendingActivities(), isEmpty);
      },
    );
  });

  group('GDPR cleanup on session end and erasure', () {
    Future<void> seedLocalData() async {
      await draftService.saveDraft(
        WorkoutDraft(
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
          userId: 1,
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

    test('UserService.deleteMe clears draft and pending queue', () async {
      ApiService.mockMode = true;
      await AuthService().login('robin.doe@epfl.ch', 'password123');
      await seedLocalData();

      await UserService().deleteMe();

      expect(await draftService.loadDraft(), isNull);
      expect(await draftService.getPendingActivities(), isEmpty);
    });
  });
}
