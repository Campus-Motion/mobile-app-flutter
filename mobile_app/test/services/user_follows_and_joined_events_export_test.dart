import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/event_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';
import 'package:mobile_app/services/user_service.dart';

void main() {
  setUp(() {
    ApiService.mockMode = true;
    MockDataService().requestOverride = null;
    MockDataService().setMockUserProfile(userId: 1);
    MockDataService().resetMockFollows();
  });

  tearDown(() {
    MockDataService().requestOverride = null;
    MockDataService().setMockUserProfile(userId: 1);
    MockDataService().resetMockFollows();
    ApiService.mockMode = false;
  });

  group('UserService follow cursor pagination', () {
    test('paginates followers and following via cursor in mock mode', () async {
      MockDataService().seedMockFollowers([
        for (var i = 0; i < 25; i++)
          {
            'id': 125 - i,
            'username': 'Follower.${125 - i}',
            'email': 'follower${125 - i}@epfl.ch',
            'role': 'student',
            'created_at': '2026-01-01T00:00:00Z',
          },
      ]);
      MockDataService().seedMockFollowing([
        for (var i = 0; i < 22; i++)
          {
            'id': 222 - i,
            'username': 'Following.${222 - i}',
            'email': 'following${222 - i}@unil.ch',
            'role': 'student',
            'created_at': '2026-01-02T00:00:00Z',
          },
      ]);

      final firstPage = await UserService().getFollowersPage(1);
      expect(firstPage.items, hasLength(20));
      expect(firstPage.hasMore, isTrue);
      expect(firstPage.nextCursor, 106);
      expect(firstPage.total, 25);
      expect(firstPage.limit, 20);

      final singleFollowerPage = await UserService().getFollowers(1, limit: 5);
      expect(singleFollowerPage, hasLength(5));
      final singleFollowingPage = await UserService().getFollowing(1, limit: 5);
      expect(singleFollowingPage, hasLength(5));

      final secondPage = await UserService().getFollowersPage(
        1,
        cursor: firstPage.nextCursor,
      );
      expect(secondPage.items, hasLength(5));
      expect(secondPage.hasMore, isFalse);
      expect(secondPage.nextCursor, isNull);

      final allFollowers = await UserService().getAllFollowers(1);
      expect(allFollowers, hasLength(25));
      expect(allFollowers.first.id, 125);
      expect(allFollowers.last.id, 101);
      expect(allFollowers.every((u) => u.email == null), isTrue);

      final allFollowing = await UserService().getAllFollowing(1);
      expect(allFollowing, hasLength(22));
      expect(allFollowing.first.id, 222);
      expect(allFollowing.last.id, 201);
    });

    test(
      'sorts unsorted and ascending mock follow records by descending ID before cursor slicing',
      () async {
        // Default mock followers are stored in ascending ID order [2, 3].
        final defaultFollowers = await UserService().getAllFollowers(
          1,
          pageSize: 1,
        );
        expect(defaultFollowers.map((u) => u.id), [3, 2]);

        MockDataService().seedMockFollowers([
          for (final id in [10, 30, 20, 5, 25])
            {
              'id': id,
              'username': 'Runner.$id',
              'email': 'runner$id@epfl.ch',
              'role': 'student',
              'created_at': '2026-01-01T00:00:00Z',
            },
        ]);

        final allFollowers = await UserService().getAllFollowers(
          1,
          pageSize: 2,
        );
        expect(allFollowers.map((u) => u.id), [30, 25, 20, 10, 5]);
      },
    );

    test(
      'sends limit and cursor query parameters and throws when pagination stalls',
      () async {
        ApiService.mockMode = false;
        final requestedUris = <Uri>[];
        final client = MockClient((request) async {
          requestedUris.add(request.url);
          if (request.url.queryParameters['cursor'] == null) {
            return http.Response(
              json.encode({
                'data': [
                  {
                    'id': 50,
                    'username': 'Alice.M',
                    'role': 'user',
                    'created_at': '2026-01-01T00:00:00Z',
                  },
                  {
                    'id': 49,
                    'username': 'Benoit.R',
                    'role': 'user',
                    'created_at': '2026-01-01T00:00:00Z',
                  },
                ],
                'meta': {
                  'total': 4,
                  'limit': 2,
                  'has_more': true,
                  'next_cursor': 49,
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          // Server erroneously returns has_more: true with the same cursor.
          return http.Response(
            json.encode({
              'data': [
                {
                  'id': 48,
                  'username': 'Claire.T',
                  'role': 'user',
                  'created_at': '2026-01-01T00:00:00Z',
                },
              ],
              'meta': {
                'total': 4,
                'limit': 2,
                'has_more': true,
                'next_cursor': 49,
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        });

        await expectLater(
          http.runWithClient(
            () => UserService().getAllFollowers(7, pageSize: 2),
            () => client,
          ),
          throwsException,
        );

        expect(requestedUris, hasLength(2));
        expect(requestedUris[0].path, '/users/7/followers');
        expect(requestedUris[0].queryParameters, {'limit': '2'});
        expect(requestedUris[1].path, '/users/7/followers');
        expect(requestedUris[1].queryParameters, {
          'limit': '2',
          'cursor': '49',
        });
      },
    );

    test(
      'isFollowing stops as soon as targetId is found and exhausts pages before returning false',
      () async {
        ApiService.mockMode = false;
        var requests = 0;
        final client = MockClient((request) async {
          requests++;
          if (request.url.queryParameters['cursor'] == null) {
            return http.Response(
              json.encode({
                'data': [
                  {
                    'id': 50,
                    'username': 'Alice.M',
                    'role': 'user',
                    'created_at': '2026-01-01T00:00:00Z',
                  },
                ],
                'meta': {
                  'total': 2,
                  'limit': 1,
                  'has_more': true,
                  'next_cursor': 50,
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          // Page 2 fails with HTTP 400.
          return http.Response('{"message":"bad request"}', 400);
        });

        final foundOnPage1 = await http.runWithClient(
          () => UserService().isFollowing(1, 50, pageSize: 1),
          () => client,
        );
        expect(foundOnPage1, isTrue);
        expect(requests, 1);

        // Missing target must still throw when page 2 fails rather than return false.
        await expectLater(
          http.runWithClient(
            () => UserService().isFollowing(1, 99, pageSize: 1),
            () => client,
          ),
          throwsException,
        );
        expect(requests, 3);
      },
    );

    test(
      'throws when server reports has_more true without a next_cursor',
      () async {
        ApiService.mockMode = false;
        final client = MockClient((_) async {
          return http.Response(
            json.encode({
              'data': [
                {
                  'id': 50,
                  'username': 'Alice.M',
                  'role': 'user',
                  'created_at': '2026-01-01T00:00:00Z',
                },
              ],
              'meta': {
                'total': 2,
                'limit': 1,
                'has_more': true,
                'next_cursor': null,
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        });

        await expectLater(
          http.runWithClient(
            () => UserService().getAllFollowing(7, pageSize: 1),
            () => client,
          ),
          throwsException,
        );
      },
    );
  });

  group('EventService.exportJoinedEvents', () {
    test(
      'paginates GET /users/me/events with limit and offset in mock mode',
      () async {
        final events = await EventService().exportJoinedEvents(pageSize: 1);
        expect(events.map((e) => e['id']), [104, 101]);
        expect(events.every((e) => e['joined_at'] != null), isTrue);
      },
    );

    test(
      'records join-time joined_at instead of account creation time when joining an event',
      () async {
        final beforeJoin = DateTime.now().toUtc().subtract(
          const Duration(seconds: 2),
        );
        await EventService().joinEvent(102);
        addTearDown(() async {
          ApiService.mockMode = true;
          await EventService().leaveEvent(102);
        });
        final afterJoin = DateTime.now().toUtc().add(
          const Duration(seconds: 2),
        );

        final events = await EventService().exportJoinedEvents();
        final joined102 = events.firstWhere((e) => e['id'] == 102);
        final joinedAt = DateTime.parse(joined102['joined_at'] as String);
        expect(joinedAt.isAfter(beforeJoin), isTrue);
        expect(joinedAt.isBefore(afterJoin), isTrue);
      },
    );

    test('supports after and before filters in MockDataService', () {
      final now = DateTime.now().toUtc().toIso8601String();
      final upcoming = MockDataService().handleGet(
        '/users/me/events?after=$now',
      );
      final upcomingData = (json.decode(upcoming.body)['data'] as List)
          .cast<Map<String, dynamic>>();
      expect(upcomingData.map((e) => e['id']), [101]);

      final past = MockDataService().handleGet('/users/me/events?before=$now');
      final pastData = (json.decode(past.body)['data'] as List)
          .cast<Map<String, dynamic>>();
      expect(pastData.map((e) => e['id']), [104]);
    });

    test('deduplicates overlapping event IDs across offset pages', () async {
      var calls = 0;
      MockDataService().requestOverride = (method, path) {
        if (method == 'GET' && path == '/users/me/events') {
          calls++;
          if (calls == 1) {
            return http.Response(
              json.encode({
                'data': [
                  {
                    'id': 301,
                    'title': 'First',
                    'joined_at': '2026-04-01T00:00:00Z',
                  },
                  {
                    'id': 302,
                    'title': 'Second',
                    'joined_at': '2026-04-02T00:00:00Z',
                  },
                ],
                'meta': {'total': 3, 'limit': 2, 'offset': 0, 'has_more': true},
              }),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }
          return http.Response(
            json.encode({
              'data': [
                {
                  'id': 302,
                  'title': 'Second',
                  'joined_at': '2026-04-02T00:00:00Z',
                },
                {
                  'id': 303,
                  'title': 'Third',
                  'joined_at': '2026-04-03T00:00:00Z',
                },
              ],
              'meta': {'total': 4, 'limit': 2, 'offset': 2, 'has_more': false},
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return null;
      };

      final events = await EventService().exportJoinedEvents(pageSize: 2);
      expect(events.map((e) => e['id']), [301, 302, 303]);
    });

    test(
      'throws when server reports has_more true with an empty data page',
      () async {
        MockDataService().requestOverride = (method, path) {
          if (method == 'GET' && path == '/users/me/events') {
            return http.Response(
              json.encode({
                'data': const <Map<String, dynamic>>[],
                'meta': {
                  'total': 1,
                  'limit': 100,
                  'offset': 0,
                  'has_more': true,
                },
              }),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }
          return null;
        };

        await expectLater(EventService().exportJoinedEvents(), throwsException);
      },
    );

    test(
      'throws on HTTP 404 or 500 instead of silently returning empty',
      () async {
        for (final status in [404, 500]) {
          MockDataService().requestOverride = (method, path) {
            if (method == 'GET' && path == '/users/me/events') {
              return http.Response('{"message":"error"}', status);
            }
            return null;
          };
          await expectLater(
            EventService().exportJoinedEvents(),
            throwsException,
          );
        }
      },
    );
  });
}
