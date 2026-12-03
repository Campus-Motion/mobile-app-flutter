import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/main.dart';
import 'package:mobile_app/screens/auth/sign_in.dart';
import 'package:mobile_app/screens/auth/welcome.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';

http.Client _unauthorizedClient({String? body}) => MockClient(
  (_) async => http.Response(
    body ?? json.encode({'message': 'Token expired'}),
    401,
    headers: {'content-type': 'application/json'},
  ),
);

void main() {
  final api = ApiService();
  final auth = AuthService();

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    ApiService.mockMode = false;
    ApiService.onSessionExpired = null;
    await api.clearToken();
    auth.clearCurrentUser();
  });

  tearDown(() async {
    ApiService.onSessionExpired = null;
    ApiService.mockMode = false;
    await api.clearToken();
    auth.clearCurrentUser();
  });

  group('ApiService 401 session handling', () {
    test(
      '401 on GET /users/me clears stored token and invokes onSessionExpired once',
      () async {
        await api.setToken('expired-jwt-token');
        var expiredCalls = 0;
        ApiService.onSessionExpired = () => expiredCalls++;

        final response = await http.runWithClient(
          () => api.get('/users/me'),
          _unauthorizedClient,
        );

        expect(response.statusCode, 401);
        expect(api.token, isNull);
        expect(await api.loadStoredToken(), isNull);
        expect(expiredCalls, 1);
      },
    );

    test(
      '401 on POST /auth/login does not trigger onSessionExpired and throws Invalid email or password',
      () async {
        await api.setToken('existing-token');
        var expiredCalls = 0;
        ApiService.onSessionExpired = () => expiredCalls++;

        await expectLater(
          http.runWithClient(
            () => auth.login('robin.doe@epfl.ch', 'wrong-password'),
            () => _unauthorizedClient(body: '{}'),
          ),
          throwsA(
            isA<Exception>().having(
              (e) => e.toString(),
              'message',
              contains('Invalid email or password'),
            ),
          ),
        );

        expect(expiredCalls, 0);
        expect(api.token, 'existing-token');
      },
    );

    test(
      '401 on POST /auth/register does not trigger onSessionExpired',
      () async {
        var expiredCalls = 0;
        ApiService.onSessionExpired = () => expiredCalls++;

        final response = await http.runWithClient(
          () => api.post('/auth/register', {
            'username': 'camille.b',
            'email': 'camille.b@epfl.ch',
            'password': 'password123',
          }),
          _unauthorizedClient,
        );

        expect(response.statusCode, 401);
        expect(expiredCalls, 0);
      },
    );

    test(
      '401 on POST /auth/logout does not trigger onSessionExpired',
      () async {
        await api.setToken('expired-jwt-token');
        var expiredCalls = 0;
        ApiService.onSessionExpired = () => expiredCalls++;

        await http.runWithClient(() => auth.logout(), _unauthorizedClient);

        expect(expiredCalls, 0);
        expect(api.token, isNull);
        expect(auth.currentUser, isNull);
      },
    );

    test(
      '401 on PUT /auth/password does not clear token or trigger onSessionExpired',
      () async {
        await api.setToken('valid-jwt-token');
        var expiredCalls = 0;
        ApiService.onSessionExpired = () => expiredCalls++;

        final response = await http.runWithClient(
          () => api.put('/auth/password', {
            'current_password': 'wrong-password',
            'new_password': 'new-password-123',
          }),
          () => _unauthorizedClient(
            body: json.encode({'message': 'Current password is incorrect'}),
          ),
        );

        expect(response.statusCode, 401);
        expect(expiredCalls, 0);
        expect(api.token, 'valid-jwt-token');
      },
    );

    test(
      'stale 401 from a previous session does not clear a newer token or trigger onSessionExpired',
      () async {
        await api.setToken('old-token');
        var expiredCalls = 0;
        ApiService.onSessionExpired = () => expiredCalls++;

        final requestStarted = Completer<void>();
        final releaseOldResponse = Completer<void>();

        final oldRequest = http.runWithClient(
          () => api.get('/users/me'),
          () => MockClient((_) async {
            requestStarted.complete();
            await releaseOldResponse.future;
            return http.Response('{"message":"Unauthorized"}', 401);
          }),
        );

        await requestStarted.future;
        await api.setToken('new-token');
        releaseOldResponse.complete();

        final staleResponse = await oldRequest;
        expect(staleResponse.statusCode, 401);
        expect(expiredCalls, 0);
        expect(api.token, 'new-token');
        expect(await api.loadStoredToken(), 'new-token');

        final currentResponse = await http.runWithClient(
          () => api.get('/activities'),
          _unauthorizedClient,
        );
        expect(currentResponse.statusCode, 401);
        expect(expiredCalls, 1);
        expect(api.token, isNull);
      },
    );

    test(
      'two concurrent requests failing with 401 invoke onSessionExpired only once',
      () async {
        await api.setToken('expired-jwt-token');
        var expiredCalls = 0;
        ApiService.onSessionExpired = () => expiredCalls++;

        final gate = Completer<void>();
        var receivedRequests = 0;

        http.Client synchronizedUnauthorizedClient() => MockClient((_) async {
          receivedRequests++;
          if (receivedRequests == 2) {
            gate.complete();
          }
          await gate.future;
          return http.Response('{"message":"Unauthorized"}', 401);
        });

        final responses = await http.runWithClient(
          () => Future.wait([api.get('/users/me'), api.get('/activities')]),
          synchronizedUnauthorizedClient,
        );

        expect(responses.map((r) => r.statusCode), [401, 401]);
        expect(api.token, isNull);
        expect(expiredCalls, 1);
      },
    );

    test(
      'a subsequent sign-in re-arms onSessionExpired for a later 401',
      () async {
        await api.setToken('first-token');
        var expiredCalls = 0;
        ApiService.onSessionExpired = () => expiredCalls++;

        await http.runWithClient(
          () => api.get('/users/me'),
          _unauthorizedClient,
        );
        expect(expiredCalls, 1);

        await api.setToken('second-token');
        await http.runWithClient(
          () => api.get('/activities'),
          _unauthorizedClient,
        );
        expect(expiredCalls, 2);
      },
    );

    test(
      '401 on uploadFile clears token and invokes onSessionExpired',
      () async {
        await api.setToken('expired-jwt-token');
        var expiredCalls = 0;
        ApiService.onSessionExpired = () => expiredCalls++;

        final response = await http.runWithClient(
          () => api.uploadFile(
            '/users/me/photo',
            bytes: [1, 2, 3],
            filename: 'avatar.jpg',
            field: 'photo',
          ),
          _unauthorizedClient,
        );

        expect(response.statusCode, 401);
        expect(api.token, isNull);
        expect(expiredCalls, 1);
      },
    );

    test(
      'mock mode never triggers onSessionExpired even on a 401 response',
      () async {
        ApiService.mockMode = true;
        await api.setToken('expired');
        var expiredCalls = 0;
        ApiService.onSessionExpired = () => expiredCalls++;

        final response = await api.get('/users/me');

        expect(response.statusCode, 401);
        expect(expiredCalls, 0);
      },
    );
  });

  group('MyApp session expiry navigation', () {
    testWidgets(
      '401 on GET /users/me clears token and currentUser, navigates to welcome screen and shows message once',
      (tester) async {
        ApiService.mockMode = true;
        await auth.login('robin.doe@epfl.ch', 'password123');
        expect(auth.currentUser, isNotNull);

        await tester.pumpWidget(const MyApp(initialRoute: AppRoutes.dashboard));
        await tester.pumpAndSettle();

        ApiService.mockMode = false;
        await api.setToken('expired-jwt-token');

        await http.runWithClient(
          () => api.get('/users/me'),
          _unauthorizedClient,
        );
        await tester.pumpAndSettle();

        expect(api.token, isNull);
        expect(await api.loadStoredToken(), isNull);
        expect(auth.currentUser, isNull);
        expect(find.byType(WelcomeScreen), findsOneWidget);
        expect(find.text(sessionExpiredMessage), findsOneWidget);
      },
    );

    testWidgets('two simultaneous 401s navigate once and show message once', (
      tester,
    ) async {
      ApiService.mockMode = true;
      await auth.login('robin.doe@epfl.ch', 'password123');

      await tester.pumpWidget(const MyApp(initialRoute: AppRoutes.dashboard));
      await tester.pumpAndSettle();

      final appHandler = ApiService.onSessionExpired!;
      var handlerCalls = 0;
      ApiService.onSessionExpired = () {
        handlerCalls++;
        appHandler();
      };

      ApiService.mockMode = false;
      await api.setToken('expired-jwt-token');

      final gate = Completer<void>();
      var receivedRequests = 0;

      http.Client synchronizedUnauthorizedClient() => MockClient((_) async {
        receivedRequests++;
        if (receivedRequests == 2) {
          gate.complete();
        }
        await gate.future;
        return http.Response('{"message":"Unauthorized"}', 401);
      });

      await http.runWithClient(
        () => Future.wait([api.get('/users/me'), api.get('/events')]),
        synchronizedUnauthorizedClient,
      );
      await tester.pumpAndSettle();

      expect(handlerCalls, 1);
      expect(auth.currentUser, isNull);
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(
        Navigator.of(tester.element(find.byType(WelcomeScreen))).canPop(),
        isFalse,
      );
      expect(find.text(sessionExpiredMessage), findsOneWidget);
    });

    testWidgets(
      '401 on POST /auth/login shows Invalid email or password and stays on sign-in screen',
      (tester) async {
        // The Ahem test font is wider than the real font; scale it down so
        // SignInScreen's existing footer row does not overflow in tests.
        tester.platformDispatcher.textScaleFactorTestValue = 0.6;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        await tester.pumpWidget(const MyApp(initialRoute: AppRoutes.signin));
        await tester.pumpAndSettle();

        final fields = find.byType(TextField);
        await tester.enterText(fields.at(0), 'robin.doe@epfl.ch');
        await tester.enterText(fields.at(1), 'wrong-password');

        await http.runWithClient(() async {
          await tester.tap(find.text('Sign In'));
          await tester.pumpAndSettle();
        }, () => _unauthorizedClient(body: '{}'));

        expect(find.byType(SignInScreen), findsOneWidget);
        expect(find.byType(WelcomeScreen), findsNothing);
        expect(find.text('Invalid email or password.'), findsOneWidget);
        expect(find.text(sessionExpiredMessage), findsNothing);
      },
    );

    testWidgets(
      '401 on GET /users/me during sign-in keeps welcome screen mounted after dialog dismissal',
      (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 0.6;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        await tester.pumpWidget(const MyApp(initialRoute: AppRoutes.signin));
        await tester.pumpAndSettle();

        final fields = find.byType(TextField);
        await tester.enterText(fields.at(0), 'robin.doe@epfl.ch');
        await tester.enterText(fields.at(1), 'password123');

        await http.runWithClient(
          () async {
            await tester.tap(find.text('Sign In'));
            await tester.pumpAndSettle();
          },
          () => MockClient((request) async {
            if (request.url.path == '/auth/login') {
              return http.Response(
                json.encode({'access_token': 'short-lived-token'}),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            return http.Response(
              json.encode({'message': 'Unauthorized'}),
              401,
              headers: {'content-type': 'application/json'},
            );
          }),
        );

        expect(api.token, isNull);
        expect(auth.currentUser, isNull);
        expect(find.byType(WelcomeScreen), findsOneWidget);
        expect(find.byType(SignInScreen), findsNothing);
        expect(
          Navigator.of(tester.element(find.byType(WelcomeScreen))).canPop(),
          isFalse,
        );
        expect(find.text(sessionExpiredMessage), findsOneWidget);
      },
    );
  });
}
