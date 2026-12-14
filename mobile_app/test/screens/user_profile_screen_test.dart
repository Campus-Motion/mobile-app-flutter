import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/main.dart';
import 'package:mobile_app/screens/app/home/index.dart';
import 'package:mobile_app/screens/app/profile/index.dart';
import 'package:mobile_app/screens/app/social/index.dart';
import 'package:mobile_app/screens/app/social/user_profile.dart';
import 'package:mobile_app/screens/auth/sign_in.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';
import 'package:mobile_app/services/user_service.dart';
import 'package:mobile_app/widgets/master_container.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    ApiService.mockMode = true;
    await AuthService().enterDemoMode();
  });

  tearDown(() async {
    MockDataService().resetMockFollows();
    await AuthService().logout();
    ApiService.mockMode = false;
  });

  group('UserProfileScreen', () {
    testWidgets('displays public member profile and toggles follow/unfollow', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          initialRoute: '/users/2',
          onGenerateInitialRoutes: AppRoutes.generateInitialRoutes,
          onGenerateRoute: AppRoutes.generateRoute,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(MasterContainer), findsOneWidget);
      expect(find.byType(UserProfileScreen), findsOneWidget);
      expect(find.text('Camille.B'), findsOneWidget);
      expect(find.text('Student • Campus Motion'), findsOneWidget);
      expect(find.text('Follow'), findsOneWidget);

      final fetched = await UserService().getUser(2);
      expect(fetched.email, isNull);

      // Toggle Follow -> Unfollow
      await tester.tap(find.text('Follow'));
      await tester.pumpAndSettle();
      expect(find.text('Unfollow'), findsOneWidget);

      // Toggle Unfollow -> Follow (restores initial mock following state)
      await tester.tap(find.text('Unfollow'));
      await tester.pumpAndSettle();
      expect(find.text('Follow'), findsOneWidget);
    });

    testWidgets(
      'hides email and health-like fields even if the API returns them',
      (tester) async {
        ApiService.mockMode = false;
        final client = MockClient((request) async {
          if (request.url.path == '/users/2') {
            return http.Response(
              json.encode({
                'id': 2,
                'username': 'Camille.B',
                'email': 'camille.secret@epfl.ch',
                'role': 'student',
                'weight_kg': 62,
                'height_cm': 170,
                'created_at': '2026-01-01T00:00:00Z',
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.url.path == '/users/1/following') {
            return http.Response(
              json.encode({'data': []}),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('{}', 404);
        });

        await http.runWithClient(() async {
          await tester.pumpWidget(
            const MaterialApp(home: UserProfileScreen(userId: 2)),
          );
          await tester.pumpAndSettle();
        }, () => client);

        expect(find.text('Camille.B'), findsOneWidget);
        expect(find.textContaining('camille.secret@epfl.ch'), findsNothing);
        expect(find.textContaining('@'), findsNothing);
        expect(find.textContaining('62'), findsNothing);
        expect(find.textContaining('170'), findsNothing);
        expect(find.textContaining('kg'), findsNothing);
        expect(find.textContaining('cm'), findsNothing);
      },
    );

    testWidgets('shows not-found message for an unknown user ID', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          initialRoute: '/users/999',
          onGenerateInitialRoutes: AppRoutes.generateInitialRoutes,
          onGenerateRoute: AppRoutes.generateRoute,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(UserProfileScreen), findsOneWidget);
      expect(find.text('Member not found'), findsOneWidget);
      expect(find.text('Go back'), findsOneWidget);
    });

    testWidgets('shows not-found message for an invalid user path', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          initialRoute: '/users/not-a-number',
          onGenerateInitialRoutes: AppRoutes.generateInitialRoutes,
          onGenerateRoute: AppRoutes.generateRoute,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(UserProfileScreen), findsOneWidget);
      expect(find.text('Member not found'), findsOneWidget);
    });

    testWidgets('shows error state on request failure and recovers on Retry', (
      tester,
    ) async {
      ApiService.mockMode = false;
      var shouldFail = true;
      final client = MockClient((request) async {
        if (request.url.path == '/users/2') {
          if (shouldFail) {
            return http.Response('{"message":"Bad request"}', 400);
          }
          return http.Response(
            json.encode({
              'id': 2,
              'username': 'Camille.B',
              'role': 'student',
              'created_at': '2026-01-01T00:00:00Z',
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/users/1/following') {
          return http.Response(
            json.encode({'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 404);
      });

      await http.runWithClient(() async {
        await tester.pumpWidget(
          const MaterialApp(home: UserProfileScreen(userId: 2)),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('Could not load this profile. Please try again.'),
          findsOneWidget,
        );
        expect(find.text('Retry'), findsOneWidget);

        shouldFail = false;
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();

        expect(find.text('Camille.B'), findsOneWidget);
        expect(find.text('Follow'), findsOneWidget);
      }, () => client);
    });

    testWidgets(
      'keeps profile visible and offers retry when following status fails to load',
      (tester) async {
        ApiService.mockMode = false;
        var followingFails = true;
        final client = MockClient((request) async {
          if (request.url.path == '/users/2') {
            return http.Response(
              json.encode({
                'id': 2,
                'username': 'Camille.B',
                'role': 'student',
                'created_at': '2026-01-01T00:00:00Z',
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.url.path == '/users/1/following') {
            if (followingFails) {
              return http.Response('{"message":"Unavailable"}', 400);
            }
            return http.Response(
              json.encode({
                'data': [
                  {
                    'id': 2,
                    'username': 'Camille.B',
                    'role': 'student',
                    'created_at': '2026-01-01T00:00:00Z',
                  },
                ],
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('{}', 404);
        });

        await http.runWithClient(() async {
          await tester.pumpWidget(
            const MaterialApp(home: UserProfileScreen(userId: 2)),
          );
          await tester.pumpAndSettle();

          // Profile is visible, but Follow is NOT falsely shown
          expect(find.text('Camille.B'), findsOneWidget);
          expect(find.text('Follow'), findsNothing);
          expect(find.text('Unfollow'), findsNothing);
          expect(find.text('Could not check follow status.'), findsOneWidget);
          expect(find.text('Retry'), findsOneWidget);

          // Retry resolves the real following status (Unfollow)
          followingFails = false;
          await tester.tap(find.text('Retry'));
          await tester.pumpAndSettle();

          expect(find.text('Unfollow'), findsOneWidget);
        }, () => client);
      },
    );

    testWidgets(
      'shows snackbar and reconciles state when follow request fails',
      (tester) async {
        ApiService.mockMode = false;
        final client = MockClient((request) async {
          if (request.url.path == '/users/2' && request.method == 'GET') {
            return http.Response(
              json.encode({
                'id': 2,
                'username': 'Camille.B',
                'role': 'student',
                'created_at': '2026-01-01T00:00:00Z',
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.url.path == '/users/1/following') {
            return http.Response(
              json.encode({'data': []}),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.url.path == '/users/2/follow' &&
              request.method == 'POST') {
            return http.Response('{"message":"Failed"}', 400);
          }
          return http.Response('{}', 404);
        });

        await http.runWithClient(() async {
          await tester.pumpWidget(
            const MaterialApp(home: UserProfileScreen(userId: 2)),
          );
          await tester.pumpAndSettle();

          expect(find.text('Follow'), findsOneWidget);
          await tester.tap(find.text('Follow'));
          await tester.pumpAndSettle();

          expect(
            find.text('Could not update follow status. Please try again.'),
            findsOneWidget,
          );
          expect(find.text('Follow'), findsOneWidget);
        }, () => client);
      },
    );

    testWidgets(
      'system Back on a root profile route falls back to dashboard after follow change',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            initialRoute: '/users/2',
            onGenerateInitialRoutes: AppRoutes.generateInitialRoutes,
            onGenerateRoute: AppRoutes.generateRoute,
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Follow'));
        await tester.pumpAndSettle();

        // Simulate system Back when UserProfileScreen is the root route
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();

        expect(find.byType(UserProfileScreen), findsNothing);
        expect(find.byType(HomeIndexScreen), findsOneWidget);
        // Restore initial following state
        await UserService().unfollowUser(2);
      },
    );

    testWidgets(
      'blocks Back navigation while a follow request is in flight and pops true once settled',
      (tester) async {
        ApiService.mockMode = false;
        final followCompleter = Completer<http.Response>();
        final client = MockClient((request) async {
          if (request.url.path == '/users/2' && request.method == 'GET') {
            return http.Response(
              json.encode({
                'id': 2,
                'username': 'Camille.B',
                'role': 'student',
                'created_at': '2026-01-01T00:00:00Z',
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.url.path == '/users/1/following') {
            return http.Response(
              json.encode({'data': []}),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.url.path == '/users/2/follow' &&
              request.method == 'POST') {
            return followCompleter.future;
          }
          return http.Response('{}', 404);
        });

        Object? popResult;
        await http.runWithClient(() async {
          await tester.pumpWidget(
            MaterialApp(
              home: Builder(
                builder: (context) => Scaffold(
                  body: ElevatedButton(
                    onPressed: () async {
                      popResult = await Navigator.pushNamed(
                        context,
                        AppRoutes.userProfilePath(2),
                      );
                    },
                    child: const Text('Open'),
                  ),
                ),
              ),
              onGenerateRoute: AppRoutes.generateRoute,
            ),
          );

          await tester.tap(find.text('Open'));
          await tester.pumpAndSettle();
          expect(find.byType(UserProfileScreen), findsOneWidget);

          // Start Follow request and leave it in flight
          await tester.tap(find.text('Follow'));
          await tester.pump();

          // Both in-app Back and system Back are blocked until request finishes
          await tester.tap(find.byTooltip('Back'));
          await tester.pump();
          await tester.binding.handlePopRoute();
          await tester.pump();
          expect(find.byType(UserProfileScreen), findsOneWidget);
          expect(popResult, isNull);

          // Finish Follow request -> Back now pops with true
          followCompleter.complete(
            http.Response(
              json.encode({'message': 'Followed user'}),
              201,
              headers: {'content-type': 'application/json'},
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.byTooltip('Back'));
          await tester.pumpAndSettle();
          expect(find.byType(UserProfileScreen), findsNothing);
          expect(popResult, isTrue);
        }, () => client);
      },
    );

    testWidgets('redirects to own profile when opening own user ID', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          initialRoute: '/users/1',
          onGenerateInitialRoutes: AppRoutes.generateInitialRoutes,
          onGenerateRoute: AppRoutes.generateRoute,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(ProfileIndexScreen), findsOneWidget);
    });

    testWidgets(
      'opening a profile link while signed out goes to sign-in then to the profile',
      (tester) async {
        await AuthService().logout();
        ApiService.mockMode = true;

        final resolved = await resolveInitialRoute(requestedRoute: '/users/2');
        expect(resolved, '/users/2');

        // Scale the wider test font down so the existing SignInScreen footer
        // row fits within MasterContainer without touching SignInScreen layout.
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(0.6)),
            child: MyApp(initialRoute: resolved),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(SignInScreen), findsOneWidget);

        await tester.enterText(find.byType(TextField).at(0), 'robin@epfl.ch');
        await tester.enterText(find.byType(TextField).at(1), 'password123');
        await tester.tap(find.text('Sign In'));
        await tester.pumpAndSettle();

        expect(find.byType(UserProfileScreen), findsOneWidget);
        expect(find.text('Camille.B'), findsOneWidget);
      },
    );
  });

  group('SocialIndexScreen member profile navigation', () {
    testWidgets(
      'tapping members in Following, Followers and Find people opens UserProfileScreen',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: SocialIndexScreen(),
            onGenerateRoute: AppRoutes.generateRoute,
          ),
        );
        await tester.pumpAndSettle();

        // Following tab -> tap Sarah.L (id 4)
        await tester.tap(find.text('Following'));
        await tester.pumpAndSettle();
        expect(find.text('Sarah.L'), findsOneWidget);
        await tester.tap(find.text('Sarah.L'));
        await tester.pumpAndSettle();
        expect(find.byType(UserProfileScreen), findsOneWidget);
        expect(find.text('Sarah.L'), findsOneWidget);
        expect(find.text('Unfollow'), findsOneWidget);

        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();

        // Followers tab -> tap Camille.B (id 2)
        await tester.tap(find.text('Followers'));
        await tester.pumpAndSettle();
        expect(find.text('Camille.B'), findsOneWidget);
        await tester.tap(find.text('Camille.B'));
        await tester.pumpAndSettle();
        expect(find.byType(UserProfileScreen), findsOneWidget);
        expect(find.text('Camille.B'), findsOneWidget);

        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();

        // Find people tab -> search 'Marc' (Marc.V) and tap the result tile
        await tester.tap(find.text('Find people'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Marc');
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();
        expect(find.text('Marc.V'), findsOneWidget);

        await tester.tap(find.text('Marc.V'));
        await tester.pumpAndSettle();
        expect(find.byType(UserProfileScreen), findsOneWidget);
        expect(find.text('Marc.V'), findsOneWidget);
      },
    );

    testWidgets(
      'recognizes followed members beyond the first 20 in UserProfileScreen and SocialIndexScreen',
      (tester) async {
        MockDataService().seedMockFollowing([
          {
            'id': 4,
            'username': 'Sarah.L',
            'email': 'sarah.l@epfl.ch',
            'role': 'student',
            'created_at': '2026-01-01T00:00:00Z',
          },
          for (var i = 100; i < 124; i++)
            {
              'id': i,
              'username': 'Runner.$i',
              'email': 'runner$i@epfl.ch',
              'role': 'student',
              'created_at': '2026-01-01T00:00:00Z',
            },
        ]);

        // Sarah.L (id 4) falls on page 2 behind 24 higher-ID followed users.
        await tester.pumpWidget(
          const MaterialApp(home: UserProfileScreen(userId: 4)),
        );
        await tester.pumpAndSettle();

        expect(find.text('Sarah.L'), findsOneWidget);
        expect(find.text('Unfollow'), findsOneWidget);

        await tester.pumpWidget(
          const MaterialApp(
            home: SocialIndexScreen(),
            onGenerateRoute: AppRoutes.generateRoute,
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Following'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Sarah');
        await tester.pumpAndSettle();
        expect(find.text('Sarah.L'), findsOneWidget);
      },
    );
  });
}
