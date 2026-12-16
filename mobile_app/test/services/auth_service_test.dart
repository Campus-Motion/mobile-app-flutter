import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile_app/services/activity_draft_service.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/error_messages.dart';
import 'package:mobile_app/services/health_key_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';

const _jsonHeaders = {'content-type': 'application/json'};

Map<String, dynamic> _userPayload({
  int id = 7,
  String username = 'Camille.B',
  String email = 'camille.b@epfl.ch',
}) => {
  'id': id,
  'username': username,
  'email': email,
  'role': 'student',
  'created_at': '2026-01-15T10:00:00Z',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final api = ApiService();
  final auth = AuthService();
  const storage = FlutterSecureStorage();

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    ActivityDraftService().setStorageForTesting(const FlutterSecureStorage());
    await ActivityDraftService().clearAll();

    ApiService.mockMode = false;
    ApiService.onSessionExpired = null;
    HealthKeyService.iterations = 1000;
    await api.clearToken();
    auth.clearCurrentUser();

    MockDataService().requestOverride = null;
    MockDataService().setMockUserProfile(userId: 1);
  });

  tearDown(() async {
    MockDataService().requestOverride = null;
    MockDataService().setMockUserProfile(userId: 1);

    await ActivityDraftService().clearAll();
    await api.clearToken();
    auth.clearCurrentUser();
    ApiService.onSessionExpired = null;
    ApiService.mockMode = false;
  });

  group('AuthService.login', () {
    test(
      'stores token in memory and secure storage and loads currentUser',
      () async {
        final requests = <http.Request>[];

        final user = await http.runWithClient(
          () => auth.login('camille.b@epfl.ch', 'CampusRun2026!'),
          () => MockClient((request) async {
            requests.add(request);
            if (request.url.path == '/auth/login') {
              return http.Response(
                json.encode({'access_token': 'real-jwt-token'}),
                200,
                headers: _jsonHeaders,
              );
            }
            if (request.url.path == '/users/me') {
              return http.Response(
                json.encode(_userPayload()),
                200,
                headers: _jsonHeaders,
              );
            }
            if (request.method == 'POST' &&
                request.url.path == '/users/me/key-envelope') {
              return http.Response(request.body, 201, headers: _jsonHeaders);
            }
            return http.Response('', 404);
          }),
        );

        // A first sign-in creates the health data key; no health record yet.
        expect(requests.map((r) => '${r.method} ${r.url.path}').toList(), [
          'POST /auth/login',
          'GET /users/me',
          'GET /users/me/key-envelope',
          'POST /users/me/key-envelope',
          'GET /health',
        ]);
        expect(requests[3].body, isNot(contains('CampusRun2026!')));
        expect(await storage.read(key: 'health_data_key'), isNotNull);
        expect(json.decode(requests[0].body), {
          'email': 'camille.b@epfl.ch',
          'password': 'CampusRun2026!',
        });
        expect(requests[1].headers['Authorization'], 'Bearer real-jwt-token');
        expect(user.username, 'Camille.B');
        expect(auth.currentUser?.id, 7);
        expect(api.isAuthenticated, isTrue);
        expect(api.token, 'real-jwt-token');
        expect(await storage.read(key: 'access_token'), 'real-jwt-token');
      },
    );

    test(
      'rejected credentials throw friendly message and never fall back to demo mode',
      () async {
        await expectLater(
          http.runWithClient(
            () => auth.login('camille.b@epfl.ch', 'wrong-password'),
            () => MockClient(
              (_) async => http.Response(
                json.encode({'message': 'Wrong email or password'}),
                401,
                headers: _jsonHeaders,
              ),
            ),
          ),
          throwsA(
            isA<UserFacingException>().having(
              (e) => e.message,
              'message',
              'Wrong email or password',
            ),
          ),
        );

        expect(ApiService.mockMode, isFalse);
        expect(api.isAuthenticated, isFalse);
        expect(api.token, isNull);
        expect(auth.currentUser, isNull);
        expect(await storage.read(key: 'access_token'), isNull);
      },
    );

    test(
      '401 without a message body falls back to Invalid email or password without demo mode',
      () async {
        await expectLater(
          http.runWithClient(
            () => auth.login('camille.b@epfl.ch', 'wrong-password'),
            () => MockClient((_) async => http.Response('{}', 401)),
          ),
          throwsA(
            isA<UserFacingException>().having(
              (e) => e.message,
              'message',
              'Invalid email or password.',
            ),
          ),
        );

        expect(ApiService.mockMode, isFalse);
        expect(api.isAuthenticated, isFalse);
        expect(auth.currentUser, isNull);
      },
    );

    test('timeout rethrows without falling back to demo mode', () async {
      await expectLater(
        http.runWithClient(
          () => auth.login('camille.b@epfl.ch', 'CampusRun2026!'),
          () => MockClient((_) async {
            throw TimeoutException('connection timed out');
          }),
        ),
        throwsA(isA<TimeoutException>()),
      );

      expect(ApiService.mockMode, isFalse);
      expect(api.isAuthenticated, isFalse);
      expect(auth.currentUser, isNull);
    });
  });

  group('AuthService.register', () {
    test(
      'posts account fields and succeeds on 201 without setting a token',
      () async {
        final requests = <http.Request>[];
        final acceptedAt = DateTime.utc(2026, 4, 12, 9, 30);

        await http.runWithClient(
          () => auth.register(
            'Camille.B',
            'camille.b@epfl.ch',
            'CampusRun26!',
            termsAcceptedAt: acceptedAt,
            termsVersion: '2026-04-12',
          ),
          () => MockClient((request) async {
            requests.add(request);
            return http.Response(
              json.encode({'message': 'Registration successful'}),
              201,
              headers: _jsonHeaders,
            );
          }),
        );

        expect(requests, hasLength(1));
        expect(requests.single.method, 'POST');
        expect(requests.single.url.path, '/auth/register');
        expect(json.decode(requests.single.body), {
          'username': 'Camille.B',
          'email': 'camille.b@epfl.ch',
          'password': 'CampusRun26!',
          'terms_accepted_at': '2026-04-12T09:30:00.000Z',
          'terms_version': '2026-04-12',
        });
        expect(api.isAuthenticated, isFalse);
        expect(auth.currentUser, isNull);
      },
    );

    test('throws UserFacingException with server message on 409', () async {
      await expectLater(
        http.runWithClient(
          () => auth.register(
            'Camille.B',
            'camille.b@epfl.ch',
            'CampusRun26!',
            termsAcceptedAt: DateTime.utc(2026, 4, 12, 9, 30),
            termsVersion: '2026-04-12',
          ),
          () => MockClient(
            (_) async => http.Response(
              json.encode({'message': 'Email is already registered.'}),
              409,
              headers: _jsonHeaders,
            ),
          ),
        ),
        throwsA(
          isA<UserFacingException>().having(
            (e) => e.message,
            'message',
            'Email is already registered.',
          ),
        ),
      );
    });
  });

  group('AuthService.logout', () {
    test(
      'clears token from memory and secure storage and resets currentUser',
      () async {
        final requests = <http.Request>[];

        await http.runWithClient(
          () async {
            await auth.login('camille.b@epfl.ch', 'CampusRun2026!');
            expect(api.isAuthenticated, isTrue);
            expect(auth.currentUser, isNotNull);
            expect(await storage.read(key: 'access_token'), 'real-jwt-token');
            expect(await storage.read(key: 'health_data_key'), isNotNull);

            await auth.logout();
            expect(await storage.read(key: 'health_data_key'), isNull);
          },
          () => MockClient((request) async {
            requests.add(request);
            if (request.url.path == '/auth/login') {
              return http.Response(
                json.encode({'access_token': 'real-jwt-token'}),
                200,
                headers: _jsonHeaders,
              );
            }
            if (request.url.path == '/users/me') {
              return http.Response(
                json.encode(_userPayload()),
                200,
                headers: _jsonHeaders,
              );
            }
            if (request.method == 'POST' &&
                request.url.path == '/users/me/key-envelope') {
              return http.Response(request.body, 201, headers: _jsonHeaders);
            }
            if (request.url.path == '/auth/logout') {
              return http.Response(
                json.encode({'message': 'Logged out'}),
                200,
                headers: _jsonHeaders,
              );
            }
            return http.Response('', 404);
          }),
        );

        expect(
          requests.where((r) => r.url.path == '/auth/logout'),
          hasLength(1),
        );
        expect(api.token, isNull);
        expect(api.isAuthenticated, isFalse);
        expect(auth.currentUser, isNull);
        expect(await storage.read(key: 'access_token'), isNull);
      },
    );

    test(
      'still clears local session even if the backend logout request fails',
      () async {
        await api.setToken('real-jwt-token');
        await http.runWithClient(
          () async {
            await auth.getProfile();
            expect(auth.currentUser, isNotNull);
            await auth.logout();
          },
          () => MockClient((request) async {
            if (request.url.path == '/users/me') {
              return http.Response(
                json.encode(_userPayload()),
                200,
                headers: _jsonHeaders,
              );
            }
            throw TimeoutException('logout timed out');
          }),
        );

        expect(api.token, isNull);
        expect(api.isAuthenticated, isFalse);
        expect(auth.currentUser, isNull);
        expect(await storage.read(key: 'access_token'), isNull);
      },
    );

    test(
      'clears token and currentUser and ends mock mode started by a demo session',
      () async {
        final demoUser = await auth.enterDemoMode();

        expect(demoUser.username, 'Robin.Doe');
        expect(ApiService.mockMode, isTrue);
        expect(api.token, AuthService.demoToken);
        expect(auth.currentUser, isNotNull);
        expect(await storage.read(key: 'access_token'), isNull);

        final realRequests = <http.Request>[];
        await http.runWithClient(
          () => auth.logout(),
          () => MockClient((request) async {
            realRequests.add(request);
            return http.Response('{}', 200, headers: _jsonHeaders);
          }),
        );

        expect(realRequests, isEmpty);
        expect(ApiService.mockMode, isFalse);
        expect(api.token, isNull);
        expect(api.isAuthenticated, isFalse);
        expect(auth.currentUser, isNull);
        expect(await storage.read(key: 'access_token'), isNull);
      },
    );
  });

  group('AuthService.restoreSession', () {
    test(
      'returns false and sends no request when no token is stored',
      () async {
        final requests = <http.Request>[];

        final restored = await http.runWithClient(
          () => auth.restoreSession(),
          () => MockClient((request) async {
            requests.add(request);
            return http.Response('{}', 200);
          }),
        );

        expect(restored, isFalse);
        expect(requests, isEmpty);
        expect(api.token, isNull);
        expect(auth.currentUser, isNull);
      },
    );

    test(
      'returns true for a valid stored token and populates currentUser',
      () async {
        FlutterSecureStorage.setMockInitialValues({
          'access_token': 'stored-valid-jwt',
        });
        final requests = <http.Request>[];

        final restored = await http.runWithClient(
          () => auth.restoreSession(),
          () => MockClient((request) async {
            requests.add(request);
            if (request.url.path == '/users/me' &&
                request.headers['Authorization'] == 'Bearer stored-valid-jwt') {
              return http.Response(
                json.encode(_userPayload()),
                200,
                headers: _jsonHeaders,
              );
            }
            return http.Response('', 401);
          }),
        );

        expect(restored, isTrue);
        expect(requests.map((r) => r.url.path), contains('/users/me'));
        expect(api.token, 'stored-valid-jwt');
        expect(api.isAuthenticated, isTrue);
        expect(auth.currentUser?.username, 'Camille.B');
        expect(await storage.read(key: 'access_token'), 'stored-valid-jwt');
      },
    );

    test(
      'returns false and clears an invalid stored token rejected by the backend',
      () async {
        FlutterSecureStorage.setMockInitialValues({
          'access_token': 'rejected-jwt',
        });

        final restored = await http.runWithClient(
          () => auth.restoreSession(),
          () => MockClient(
            (_) async => http.Response(
              json.encode({'message': 'Invalid token'}),
              403,
              headers: _jsonHeaders,
            ),
          ),
        );

        expect(restored, isFalse);
        expect(api.token, isNull);
        expect(api.isAuthenticated, isFalse);
        expect(auth.currentUser, isNull);
        expect(await storage.read(key: 'access_token'), isNull);
      },
    );

    test(
      'returns false and clears an expired stored token in mock mode',
      () async {
        ApiService.mockMode = true;
        FlutterSecureStorage.setMockInitialValues({'access_token': 'expired'});

        final restored = await auth.restoreSession();

        expect(restored, isFalse);
        expect(api.token, isNull);
        expect(api.isAuthenticated, isFalse);
        expect(auth.currentUser, isNull);
        expect(await storage.read(key: 'access_token'), isNull);
      },
    );

    test(
      'rejects and clears a stored demo or mock token outside mock mode without network calls',
      () async {
        for (final token in [
          AuthService.demoToken,
          MockDataService.loginToken,
        ]) {
          FlutterSecureStorage.setMockInitialValues({'access_token': token});
          final requests = <http.Request>[];

          final restored = await http.runWithClient(
            () => auth.restoreSession(),
            () => MockClient((request) async {
              requests.add(request);
              return http.Response(
                json.encode(_userPayload()),
                200,
                headers: _jsonHeaders,
              );
            }),
          );

          expect(restored, isFalse);
          expect(requests, isEmpty);
          expect(api.token, isNull);
          expect(auth.currentUser, isNull);
          expect(await storage.read(key: 'access_token'), isNull);
        }
      },
    );
  });

  group('ApiService.isDemoModeAvailable', () {
    test('is false in release mode unless mock mode is active', () {
      ApiService.mockMode = false;
      expect(ApiService.isDemoModeAvailable(debugBuild: false), isFalse);
      expect(ApiService.isDemoModeAvailable(debugBuild: true), isTrue);

      ApiService.mockMode = true;
      expect(ApiService.isDemoModeAvailable(debugBuild: false), isTrue);
    });
  });
}
