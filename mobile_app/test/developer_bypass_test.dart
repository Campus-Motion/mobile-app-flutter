import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile_app/main.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';
import 'package:mobile_app/services/activity_service.dart';
import 'package:mobile_app/services/event_service.dart';
import 'package:mobile_app/services/news_service.dart';
import 'package:mobile_app/services/user_service.dart';
import 'package:mobile_app/models/activity.dart';

void main() {
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    ApiService.mockMode = true;
    await ApiService().clearToken();
  });

  tearDown(() async {
    await ApiService().clearToken();
    ApiService.mockMode = false;
  });

  group('Developer Bypass & MockDataService Tests', () {
    test('MockDataService handles core endpoints', () {
      final mock = MockDataService();

      final userRes = mock.handleGet('/users/me');
      expect(userRes.statusCode, 200);
      expect(userRes.body, contains('Robin.Doe'));

      final newsRes = mock.handleGet('/news');
      expect(newsRes.statusCode, 200);
      expect(newsRes.body, contains('Welcome to Campus Motion 2026!'));

      final eventsRes = mock.handleGet('/events');
      expect(eventsRes.statusCode, 200);
      expect(eventsRes.body, contains('Sunset Lake Trail Run'));

      final activitiesRes = mock.handleGet('/activities');
      expect(activitiesRes.statusCode, 200);
      expect(activitiesRes.body, contains('Morning Campus Run'));
    });

    test('AuthService.enterDemoMode initializes valid demo session', () async {
      final auth = AuthService();
      final user = await auth.enterDemoMode();

      expect(user.username, 'Robin.Doe');
      expect(user.email, 'robin.doe@epfl.ch');
      expect(auth.currentUser, isNotNull);
      expect(ApiService().isAuthenticated, isTrue);
      expect(ApiService.mockMode, isTrue);
    });

    test('Domain services function seamlessly via mock bypass', () async {
      final userService = UserService();
      final activityService = ActivityService();
      final eventService = EventService();
      final newsService = NewsService();

      // User profile
      final me = await userService.getMe();
      expect(me.username, 'Robin.Doe');

      // Preferences
      final prefs = await userService.getPreferences();
      expect(prefs.preferredSports, contains('running'));

      // News
      final news = await newsService.fetchLatestNews();
      expect(news.isNotEmpty, isTrue);

      // Events
      final events = await eventService.getEvents();
      expect(events.isNotEmpty, isTrue);
      expect(events.any((e) => e.title == 'Past Campus Welcome Run'), isTrue);

      final upcomingEvents = await eventService.getEvents(
        after: DateTime.now().toIso8601String(),
      );
      expect(
        upcomingEvents.any((e) => e.title == 'Past Campus Welcome Run'),
        isFalse,
      );
      expect(
        upcomingEvents.any((e) => e.title == 'Sunset Lake Trail Run'),
        isTrue,
      );

      // Activities & creation
      final initialActivities = await activityService.getActivities();
      final initialCount = initialActivities.length;

      final created = await activityService.createActivity(
        Activity(
          id: 0,
          title: 'Demo Test Run',
          type: 'run',
          userId: 1,
          isPublic: true,
          duration: 42.0,
          createdAt: DateTime.now(),
        ),
      );
      expect(created.title, 'Demo Test Run');

      final updatedActivities = await activityService.getActivities();
      expect(updatedActivities.length, initialCount + 1);
    });

    test(
      'After signing in and restarting, dashboard opens without asking for credentials',
      () async {
        final auth = AuthService();
        final api = ApiService();

        await auth.login('robin.doe@epfl.ch', 'password123');
        expect(api.token, 'mock-dev-jwt-token');

        // Simulate app restart by clearing in-memory reference via re-reading from secure storage
        final route = await resolveInitialRoute();
        expect(route, AppRoutes.dashboard);
        expect(api.isAuthenticated, isTrue);
        expect(auth.currentUser?.username, 'Robin.Doe');
      },
    );

    test(
      'After signing out and restarting, the welcome screen opens',
      () async {
        final auth = AuthService();
        final api = ApiService();

        await auth.login('robin.doe@epfl.ch', 'password123');
        expect(api.isAuthenticated, isTrue);

        await auth.logout();
        expect(api.isAuthenticated, isFalse);
        expect(await api.loadStoredToken(), isNull);

        final route = await resolveInitialRoute();
        expect(route, AppRoutes.login);
        expect(api.isAuthenticated, isFalse);
        expect(auth.currentUser, isNull);
      },
    );

    test(
      'An expired or rejected stored token is deleted and the welcome screen opens',
      () async {
        final auth = AuthService();
        final api = ApiService();

        await api.setToken('expired');
        expect(await api.loadStoredToken(), 'expired');

        final route = await resolveInitialRoute();
        expect(route, AppRoutes.login);
        expect(api.token, isNull);
        expect(await api.loadStoredToken(), isNull);
        expect(auth.currentUser, isNull);
      },
    );
  });

  group('Demo session', () {
    final jsonHeaders = {'content-type': 'application/json'};

    /// Answers like the real API and records every request it receives.
    MockClient realApi(List<http.Request> requests) => MockClient((r) async {
      requests.add(r);
      if (r.url.path == '/auth/login') {
        return http.Response(
          json.encode({'access_token': 'real-token'}),
          200,
          headers: jsonHeaders,
        );
      }
      if (r.url.path == '/auth/register') {
        return http.Response('{}', 201, headers: jsonHeaders);
      }
      return http.Response(
        json.encode({
          'id': 7,
          'username': 'real.user',
          'email': 'real.user@epfl.ch',
          'role': 'user',
          'created_at': '2026-01-01T00:00:00Z',
        }),
        200,
        headers: jsonHeaders,
      );
    });

    void expectOnlyRealApiWithoutDemoToken(List<http.Request> requests) {
      expect(requests, isNotEmpty);
      for (final request in requests) {
        expect(request.url.host, 'api.campusmotion.ch');
        expect(request.headers['Authorization'], isNot(contains('demo')));
      }
    }

    test('logging out ends mock mode, so the next sign-in is real', () async {
      final auth = AuthService();
      await auth.enterDemoMode();
      expect(ApiService.mockMode, isTrue);

      await auth.logout();
      expect(ApiService.mockMode, isFalse);
      expect(ApiService().isAuthenticated, isFalse);

      final requests = <http.Request>[];
      final user = await http.runWithClient(
        () => auth.login('real.user@epfl.ch', 'password'),
        () => realApi(requests),
      );

      expect(user.username, 'real.user');
      expect(ApiService().token, 'real-token');
      expectOnlyRealApiWithoutDemoToken(requests);
    });

    test(
      'signing in without logging out first still reaches the real API',
      () async {
        final auth = AuthService();
        await auth.enterDemoMode();

        final requests = <http.Request>[];
        final user = await http.runWithClient(
          () => auth.login('real.user@epfl.ch', 'password'),
          () => realApi(requests),
        );

        expect(ApiService.mockMode, isFalse);
        expect(user.username, 'real.user');
        expectOnlyRealApiWithoutDemoToken(requests);
      },
    );

    test('signing up after a demo session reaches the real API', () async {
      final auth = AuthService();
      await auth.enterDemoMode();

      final requests = <http.Request>[];
      await http.runWithClient(
        () => auth.register(
          'real.user',
          'real.user@epfl.ch',
          'password',
          termsAcceptedAt: DateTime.utc(2026, 4, 1),
          termsVersion: '1.0',
        ),
        () => realApi(requests),
      );

      expect(ApiService.mockMode, isFalse);
      expectOnlyRealApiWithoutDemoToken(requests);
    });

    test(
      'entering demo mode ends a real session and its stored token',
      () async {
        final api = ApiService();
        await api.setToken('real-token');

        await AuthService().enterDemoMode();

        expect(api.token, AuthService.demoToken);
        expect(await api.loadStoredToken(), isNull);
        expect(await resolveInitialRoute(), AppRoutes.login);
      },
    );

    test(
      'entering demo mode clears a stored token that was never loaded',
      () async {
        FlutterSecureStorage.setMockInitialValues({
          'access_token': 'real-token',
        });
        final api = ApiService();
        expect(api.isAuthenticated, isFalse);

        await AuthService().enterDemoMode();

        expect(await api.loadStoredToken(), isNull);
      },
    );

    test('the demo token is never written to secure storage', () async {
      await AuthService().enterDemoMode();

      expect(ApiService().token, AuthService.demoToken);
      expect(await ApiService().loadStoredToken(), isNull);
    });

    test('a stored demo token is ignored and cleared on restart', () async {
      await ApiService().setToken(AuthService.demoToken);

      final route = await resolveInitialRoute();

      expect(route, AppRoutes.login);
      expect(ApiService().token, isNull);
      expect(await ApiService().loadStoredToken(), isNull);
    });

    for (final stored in [AuthService.demoToken, MockDataService.loginToken]) {
      test('a stored $stored never reaches the real API on restart', () async {
        ApiService.mockMode = false;
        await ApiService().setToken(stored);

        final requests = <http.Request>[];
        final route = await http.runWithClient(
          resolveInitialRoute,
          () => realApi(requests),
        );

        expect(requests, isEmpty);
        expect(route, AppRoutes.login);
        expect(ApiService().token, isNull);
        expect(await ApiService().loadStoredToken(), isNull);
      });
    }
  });
}
