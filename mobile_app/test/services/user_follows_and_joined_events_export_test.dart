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
      'sends limit and cursor query parameters and guards against repeated cursors',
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
                  'total': 3,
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
                'total': 3,
                'limit': 2,
                'has_more': true,
                'next_cursor': 49,
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        });

        final followers = await http.runWithClient(
          () => UserService().getAllFollowers(7, pageSize: 2),
          () => client,
        );

        expect(requestedUris, hasLength(2));
        expect(requestedUris[0].path, '/users/7/followers');
        expect(requestedUris[0].queryParameters, {'limit': '2'});
        expect(requestedUris[1].path, '/users/7/followers');
        expect(requestedUris[1].queryParameters, {
          'limit': '2',
          'cursor': '49',
        });
        expect(followers.map((u) => u.id), [50, 49, 48]);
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
