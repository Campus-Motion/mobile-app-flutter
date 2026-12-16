import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/screens/app/social/index.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';
import 'package:mobile_app/widgets/app_card.dart';
import 'package:mobile_app/widgets/empty_state.dart';
import 'package:mobile_app/widgets/error_state.dart';
import 'package:mobile_app/widgets/user_list_tile.dart';

void main() {
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    await AuthService().enterDemoMode();
  });

  tearDown(() async {
    MockDataService().requestOverride = null;
    await ApiService().clearToken();
    ApiService.mockMode = false;
  });

  Future<void> openFindPeople(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: const SocialIndexScreen(),
        onGenerateRoute: AppRoutes.generateRoute,
      ),
    );
    await tester.pumpAndSettle();
    // The tab bar scrolls: bring the tab into view before tapping it.
    await tester.ensureVisible(find.text('Find people'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Find people'));
    await tester.pumpAndSettle();
  }

  Future<void> typeQuery(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
  }

  testWidgets('shows the hint until 2 letters are typed', (tester) async {
    await openFindPeople(tester);
    expect(find.text('Type at least 2 letters of a username.'), findsOneWidget);

    await typeQuery(tester, 'c');
    expect(find.text('Type at least 2 letters of a username.'), findsOneWidget);
    expect(find.text('Camille.B'), findsNothing);
  });

  testWidgets('lists matching members and an empty state', (tester) async {
    await openFindPeople(tester);

    await typeQuery(tester, 'ca');
    expect(find.text('Camille.B'), findsOneWidget);
    expect(find.text('Follow'), findsOneWidget);

    await typeQuery(tester, 'zz');
    expect(find.text('No members match "zz"'), findsOneWidget);
  });

  testWidgets('waits for a pause before searching', (tester) async {
    await openFindPeople(tester);

    await tester.enterText(find.byType(TextField), 'ca');
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Camille.B'), findsNothing);

    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.text('Camille.B'), findsOneWidget);
  });

  testWidgets('following from the results updates the button and the '
      'Following tab', (tester) async {
    await openFindPeople(tester);
    await typeQuery(tester, 'marc');

    await tester.tap(find.text('Follow'));
    await tester.pumpAndSettle();
    expect(find.text('Unfollow'), findsOneWidget);

    await tester.tap(find.text('Following'));
    await tester.pumpAndSettle();
    expect(find.text('Marc.V'), findsOneWidget);
  });

  testWidgets('shows an error with retry when the search fails', (
    tester,
  ) async {
    await openFindPeople(tester);
    // Without the mock, the test HTTP client answers 400 to every request.
    ApiService.mockMode = false;

    await typeQuery(tester, 'ca');
    expect(find.text('Search is unavailable right now.'), findsOneWidget);

    ApiService.mockMode = true;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Camille.B'), findsOneWidget);
  });

  group('inline follow button loading', () {
    const jsonHeaders = {'content-type': 'application/json'};

    Map<String, dynamic> userJson(int id, String username) => {
      'id': id,
      'username': username,
      'role': 'student',
      'created_at': '2026-01-01T00:00:00Z',
    };

    Finder tileFor(String username) => find.ancestor(
      of: find.text(username),
      matching: find.byType(UserListTile),
    );

    Finder buttonFor(String username) => find.descendant(
      of: tileFor(username),
      matching: find.byType(ElevatedButton),
    );

    Finder spinnerFor(String username) => find.descendant(
      of: buttonFor(username),
      matching: find.byType(CircularProgressIndicator),
    );

    testWidgets(
      'shows inline loading on the tapped follower without opening a modal '
      'dialog, blocks repeat taps, and keeps the list scrollable',
      (tester) async {
        final semantics = tester.ensureSemantics();
        try {
          tester.view.physicalSize = const Size(800, 1200);
          tester.view.devicePixelRatio = 2.0;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          ApiService.mockMode = false;
          final followCompleter = Completer<http.Response>();
          var followCalls = 0;
          var isFollowingCamille = false;

          final followers = [
            userJson(2, 'Camille.B'),
            userJson(3, 'Lucas.M'),
            for (var i = 10; i < 20; i++) userJson(i, 'Runner.$i'),
          ];

          final client = MockClient((request) async {
            if (request.method == 'GET' &&
                request.url.path == '/users/1/followers') {
              return http.Response(
                json.encode({'data': followers}),
                200,
                headers: jsonHeaders,
              );
            }
            if (request.method == 'GET' &&
                request.url.path == '/users/1/following') {
              final following = isFollowingCamille
                  ? [userJson(2, 'Camille.B')]
                  : <Map<String, dynamic>>[];
              return http.Response(
                json.encode({'data': following}),
                200,
                headers: jsonHeaders,
              );
            }
            if (request.method == 'POST' &&
                request.url.path == '/users/2/follow') {
              followCalls++;
              return followCompleter.future;
            }
            return http.Response(
              json.encode({'data': []}),
              200,
              headers: jsonHeaders,
            );
          });

          await http.runWithClient(() async {
            await tester.pumpWidget(
              MaterialApp(
                home: const SocialIndexScreen(),
                onGenerateRoute: AppRoutes.generateRoute,
              ),
            );
            await tester.pumpAndSettle();

            await tester.tap(find.text('Followers'));
            await tester.pumpAndSettle();

            expect(find.text('Camille.B'), findsOneWidget);
            expect(find.text('Lucas.M'), findsOneWidget);

            // Tap Follow on Camille.B while the request stays in flight.
            await tester.tap(buttonFor('Camille.B'));
            await tester.pump();

            // No modal dialog is pushed on top of the screen.
            final route = ModalRoute.of(
              tester.element(find.byType(SocialIndexScreen)),
            )!;
            expect(route.isCurrent, isTrue);
            expect(find.byType(Dialog), findsNothing);

            // Only Camille.B's button shows a spinner and is disabled.
            expect(spinnerFor('Camille.B'), findsOneWidget);
            expect(
              find.bySemanticsLabel('Following Camille.B'),
              findsOneWidget,
            );
            expect(
              tester.widget<ElevatedButton>(buttonFor('Camille.B')).onPressed,
              isNull,
            );
            expect(spinnerFor('Lucas.M'), findsNothing);
            expect(
              tester.widget<ElevatedButton>(buttonFor('Lucas.M')).onPressed,
              isNotNull,
            );

            // Repeat taps on the pending button do not fire a second request or
            // fall through to the tile's profile navigation.
            await tester.tap(buttonFor('Camille.B'));
            await tester.pump();
            expect(followCalls, 1);
            expect(route.isCurrent, isTrue);

            // The rest of the screen stays visible and scrollable.
            final scrollableFinder = find.descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            );
            final scrollableState = tester.state<ScrollableState>(
              scrollableFinder,
            );
            expect(scrollableState.position.pixels, 0);
            await tester.drag(find.byType(ListView), const Offset(0, -300));
            await tester.pump();
            expect(scrollableState.position.pixels, greaterThan(0));

            // Scroll back so Camille.B is visible and resolve the request.
            scrollableState.position.jumpTo(0);
            await tester.pump();

            isFollowingCamille = true;
            followCompleter.complete(
              http.Response(
                json.encode({'message': 'Followed user'}),
                201,
                headers: jsonHeaders,
              ),
            );
            await tester.pumpAndSettle();

            // Button exits loading state and reflects the updated status.
            expect(spinnerFor('Camille.B'), findsNothing);
            expect(
              find.descendant(
                of: buttonFor('Camille.B'),
                matching: find.text('Unfollow'),
              ),
              findsOneWidget,
            );
            expect(
              tester.widget<ElevatedButton>(buttonFor('Camille.B')).onPressed,
              isNotNull,
            );
          }, () => client);
        } finally {
          semantics.dispose();
        }
      },
    );

    testWidgets(
      'returns the button cleanly to its interactive state when unfollow fails',
      (tester) async {
        final semantics = tester.ensureSemantics();
        try {
          ApiService.mockMode = false;
          final unfollowCompleter = Completer<http.Response>();

          final client = MockClient((request) async {
            if (request.method == 'GET' &&
                request.url.path == '/users/1/followers') {
              return http.Response(
                json.encode({'data': []}),
                200,
                headers: jsonHeaders,
              );
            }
            if (request.method == 'GET' &&
                request.url.path == '/users/1/following') {
              return http.Response(
                json.encode({
                  'data': [userJson(4, 'Sarah.L')],
                }),
                200,
                headers: jsonHeaders,
              );
            }
            if (request.method == 'DELETE' &&
                request.url.path == '/users/4/follow') {
              return unfollowCompleter.future;
            }
            return http.Response(
              json.encode({'data': []}),
              200,
              headers: jsonHeaders,
            );
          });

          await http.runWithClient(() async {
            await tester.pumpWidget(
              MaterialApp(
                home: const SocialIndexScreen(),
                onGenerateRoute: AppRoutes.generateRoute,
              ),
            );
            await tester.pumpAndSettle();

            await tester.tap(find.text('Following'));
            await tester.pumpAndSettle();

            await tester.tap(buttonFor('Sarah.L'));
            await tester.pump();

            final route = ModalRoute.of(
              tester.element(find.byType(SocialIndexScreen)),
            )!;
            expect(route.isCurrent, isTrue);
            expect(spinnerFor('Sarah.L'), findsOneWidget);
            expect(
              find.bySemanticsLabel('Unfollowing Sarah.L'),
              findsOneWidget,
            );
            expect(
              tester.widget<ElevatedButton>(buttonFor('Sarah.L')).onPressed,
              isNull,
            );

            unfollowCompleter.complete(
              http.Response(
                json.encode({'detail': 'failed'}),
                400,
                headers: jsonHeaders,
              ),
            );
            await tester.pumpAndSettle();

            expect(spinnerFor('Sarah.L'), findsNothing);
            expect(
              find.descendant(
                of: buttonFor('Sarah.L'),
                matching: find.text('Unfollow'),
              ),
              findsOneWidget,
            );
            expect(
              tester.widget<ElevatedButton>(buttonFor('Sarah.L')).onPressed,
              isNotNull,
            );
            expect(
              find.text('Could not unfollow Sarah.L. Please try again.'),
              findsOneWidget,
            );
          }, () => client);
        } finally {
          semantics.dispose();
        }
      },
    );

    testWidgets(
      'shows inline loading on the tapped search result without a modal dialog',
      (tester) async {
        ApiService.mockMode = false;
        final followCompleter = Completer<http.Response>();
        var isFollowingCamille = false;

        final client = MockClient((request) async {
          if (request.method == 'GET' &&
              request.url.path == '/users/1/followers') {
            return http.Response(
              json.encode({'data': []}),
              200,
              headers: jsonHeaders,
            );
          }
          if (request.method == 'GET' &&
              request.url.path == '/users/1/following') {
            final following = isFollowingCamille
                ? [userJson(2, 'Camille.B')]
                : <Map<String, dynamic>>[];
            return http.Response(
              json.encode({'data': following}),
              200,
              headers: jsonHeaders,
            );
          }
          if (request.method == 'GET' && request.url.path == '/users/search') {
            return http.Response(
              json.encode({
                'data': [userJson(2, 'Camille.B'), userJson(3, 'Carla.D')],
              }),
              200,
              headers: jsonHeaders,
            );
          }
          if (request.method == 'POST' &&
              request.url.path == '/users/2/follow') {
            return followCompleter.future;
          }
          return http.Response(
            json.encode({'data': []}),
            200,
            headers: jsonHeaders,
          );
        });

        await http.runWithClient(() async {
          await openFindPeople(tester);
          await typeQuery(tester, 'ca');

          await tester.tap(buttonFor('Camille.B'));
          await tester.pump();

          final route = ModalRoute.of(
            tester.element(find.byType(SocialIndexScreen)),
          )!;
          expect(route.isCurrent, isTrue);
          expect(spinnerFor('Camille.B'), findsOneWidget);
          expect(
            tester.widget<ElevatedButton>(buttonFor('Camille.B')).onPressed,
            isNull,
          );
          expect(spinnerFor('Carla.D'), findsNothing);
          expect(
            tester.widget<ElevatedButton>(buttonFor('Carla.D')).onPressed,
            isNotNull,
          );

          isFollowingCamille = true;
          followCompleter.complete(
            http.Response(
              json.encode({'message': 'Followed user'}),
              201,
              headers: jsonHeaders,
            ),
          );
          await tester.pumpAndSettle();

          expect(spinnerFor('Camille.B'), findsNothing);
          expect(
            find.descendant(
              of: buttonFor('Camille.B'),
              matching: find.text('Unfollow'),
            ),
            findsOneWidget,
          );
        }, () => client);
      },
    );

    testWidgets(
      'ignores completion cleanly when the screen closes during a follow request',
      (tester) async {
        ApiService.mockMode = false;
        final followCompleter = Completer<http.Response>();

        final client = MockClient((request) async {
          if (request.method == 'GET' &&
              request.url.path == '/users/1/followers') {
            return http.Response(
              json.encode({
                'data': [userJson(2, 'Camille.B')],
              }),
              200,
              headers: jsonHeaders,
            );
          }
          if (request.method == 'GET' &&
              request.url.path == '/users/1/following') {
            return http.Response(
              json.encode({'data': []}),
              200,
              headers: jsonHeaders,
            );
          }
          if (request.method == 'POST' &&
              request.url.path == '/users/2/follow') {
            return followCompleter.future;
          }
          return http.Response(
            json.encode({'data': []}),
            200,
            headers: jsonHeaders,
          );
        });

        await http.runWithClient(() async {
          await tester.pumpWidget(
            MaterialApp(
              home: const SocialIndexScreen(),
              onGenerateRoute: AppRoutes.generateRoute,
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.text('Followers'));
          await tester.pumpAndSettle();

          await tester.tap(buttonFor('Camille.B'));
          await tester.pump();

          await tester.pumpWidget(const SizedBox());
          followCompleter.complete(
            http.Response(
              json.encode({'message': 'Followed user'}),
              201,
              headers: jsonHeaders,
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 50));
        }, () => client);

        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'ignores stale social refresh and keeps pending rows visible during '
      'overlapping follows',
      (tester) async {
        ApiService.mockMode = false;
        final followCamille = Completer<http.Response>();
        final followLucas = Completer<http.Response>();
        final staleRefreshCompleter = Completer<http.Response>();
        var followingCalls = 0;

        final followers = [userJson(2, 'Camille.B'), userJson(3, 'Lucas.M')];

        final client = MockClient((request) async {
          if (request.method == 'GET' &&
              request.url.path == '/users/1/followers') {
            return http.Response(
              json.encode({'data': followers}),
              200,
              headers: jsonHeaders,
            );
          }
          if (request.method == 'GET' &&
              request.url.path == '/users/1/following') {
            followingCalls++;
            if (followingCalls == 1) {
              return http.Response(
                json.encode({'data': <Map<String, dynamic>>[]}),
                200,
                headers: jsonHeaders,
              );
            }
            if (followingCalls == 2) {
              return staleRefreshCompleter.future;
            }
            return http.Response(
              json.encode({
                'data': [userJson(2, 'Camille.B'), userJson(3, 'Lucas.M')],
              }),
              200,
              headers: jsonHeaders,
            );
          }
          if (request.method == 'POST' &&
              request.url.path == '/users/2/follow') {
            return followCamille.future;
          }
          if (request.method == 'POST' &&
              request.url.path == '/users/3/follow') {
            return followLucas.future;
          }
          return http.Response(
            json.encode({'data': []}),
            200,
            headers: jsonHeaders,
          );
        });

        await http.runWithClient(() async {
          await tester.pumpWidget(
            MaterialApp(
              home: const SocialIndexScreen(),
              onGenerateRoute: AppRoutes.generateRoute,
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.text('Followers'));
          await tester.pumpAndSettle();

          await tester.tap(buttonFor('Camille.B'));
          await tester.pump();
          await tester.tap(buttonFor('Lucas.M'));
          await tester.pump();

          expect(spinnerFor('Camille.B'), findsOneWidget);
          expect(spinnerFor('Lucas.M'), findsOneWidget);

          followCamille.complete(
            http.Response(
              json.encode({'message': 'Followed user'}),
              201,
              headers: jsonHeaders,
            ),
          );
          await tester.pump();
          await tester.pump();

          // Post-follow refresh does not replace the list with a full-tab
          // loading spinner while Lucas.M's follow is still in flight.
          expect(spinnerFor('Lucas.M'), findsOneWidget);
          expect(spinnerFor('Camille.B'), findsOneWidget);

          followLucas.complete(
            http.Response(
              json.encode({'message': 'Followed user'}),
              201,
              headers: jsonHeaders,
            ),
          );
          await tester.pump();
          await tester.pump();

          expect(spinnerFor('Lucas.M'), findsNothing);
          expect(
            find.descendant(
              of: buttonFor('Lucas.M'),
              matching: find.text('Unfollow'),
            ),
            findsOneWidget,
          );

          // The older refresh resolves late with stale data missing Lucas.M.
          staleRefreshCompleter.complete(
            http.Response(
              json.encode({
                'data': [userJson(2, 'Camille.B')],
              }),
              200,
              headers: jsonHeaders,
            ),
          );
          await tester.pumpAndSettle();

          expect(spinnerFor('Camille.B'), findsNothing);
          expect(spinnerFor('Lucas.M'), findsNothing);
          expect(
            find.descendant(
              of: buttonFor('Camille.B'),
              matching: find.text('Unfollow'),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: buttonFor('Lucas.M'),
              matching: find.text('Unfollow'),
            ),
            findsOneWidget,
          );
        }, () => client);
      },
    );
  });

  group('social connections load states', () {
    Future<void> pumpSocialScreen(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: const SocialIndexScreen(),
          onGenerateRoute: AppRoutes.generateRoute,
        ),
      );
      await tester.pumpAndSettle();
    }

    void expectNoRawErrorText(WidgetTester tester, {Finder? within}) {
      final finder = within != null
          ? find.descendant(of: within, matching: find.byType(Text))
          : find.byType(Text);
      final texts = tester
          .widgetList<Text>(finder)
          .map((t) => t.data ?? '')
          .where((s) => s.isNotEmpty)
          .toList();
      expect(texts, isNotEmpty);
      for (final text in texts) {
        expect(text, isNot(contains('Exception')));
        expect(text, isNot(contains('500')));
        expect(text, isNot(contains('SQLSTATE')));
        expect(text, isNot(contains('Failed to load')));
        expect(text, isNot(contains('Connection reset')));
      }
    }

    testWidgets(
      'shows ErrorState with retry and no raw exception text when loading '
      'fails, then recovers on retry',
      (tester) async {
        MockDataService().requestOverride = (method, path) {
          if (method == 'GET' &&
              (path == '/users/1/followers' || path == '/users/1/following')) {
            return http.Response(
              '{"detail":"SQLSTATE 500 internal error"}',
              500,
            );
          }
          return null;
        };

        await pumpSocialScreen(tester);

        await tester.tap(find.text('Following'));
        await tester.pumpAndSettle();

        expect(find.byType(ErrorState), findsOneWidget);
        expect(
          find.text('Could not load social connections. Please try again.'),
          findsOneWidget,
        );
        expect(find.text('Retry'), findsOneWidget);
        expect(find.byType(EmptyState), findsNothing);
        expectNoRawErrorText(tester);

        await tester.tap(find.text('Followers'));
        await tester.pumpAndSettle();

        expect(find.byType(ErrorState), findsOneWidget);
        expect(
          find.text('Could not load social connections. Please try again.'),
          findsOneWidget,
        );
        expect(find.text('Retry'), findsOneWidget);
        expect(find.byType(EmptyState), findsNothing);
        expectNoRawErrorText(tester);

        MockDataService().requestOverride = null;
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();

        expect(find.byType(ErrorState), findsNothing);
        expect(find.text('Camille.B'), findsOneWidget);

        await tester.tap(find.text('Following'));
        await tester.pumpAndSettle();
        expect(find.text('Sarah.L'), findsOneWidget);
      },
    );

    testWidgets(
      'shows connection-friendly ErrorState without raw exception text on '
      'network error',
      (tester) async {
        MockDataService().requestOverride = (method, path) {
          if (method == 'GET' && path == '/users/1/followers') {
            throw http.ClientException('Connection reset by peer');
          }
          return null;
        };

        await pumpSocialScreen(tester);

        await tester.tap(find.text('Following'));
        await tester.pumpAndSettle();

        expect(find.byType(ErrorState), findsOneWidget);
        expect(
          find.text(
            'Could not load social connections. Check your connection and try again.',
          ),
          findsOneWidget,
        );
        expectNoRawErrorText(tester);
      },
    );

    testWidgets('empty Following and Followers tabs reuse EmptyState', (
      tester,
    ) async {
      MockDataService().requestOverride = (method, path) {
        if (method == 'GET' &&
            (path == '/users/1/followers' || path == '/users/1/following')) {
          return http.Response(json.encode({'data': []}), 200);
        }
        return null;
      };

      await pumpSocialScreen(tester);

      await tester.tap(find.text('Following'));
      await tester.pumpAndSettle();

      expect(find.byType(EmptyState), findsOneWidget);
      expect(find.text('You are not following anyone yet.'), findsOneWidget);
      expect(find.byType(ErrorState), findsNothing);

      await tester.tap(find.text('Followers'));
      await tester.pumpAndSettle();

      expect(find.byType(EmptyState), findsOneWidget);
      expect(find.text('You do not have any followers yet.'), findsOneWidget);
      expect(find.byType(ErrorState), findsNothing);
    });

    testWidgets(
      'shows friendly SnackBar without raw exception text when follow fails',
      (tester) async {
        MockDataService().requestOverride = (method, path) {
          if (method == 'GET' && path == '/users/1/following') {
            return http.Response(json.encode({'data': []}), 200);
          }
          if (method == 'POST' && path == '/users/2/follow') {
            return http.Response(
              '{"detail":"SQLSTATE 500 internal error"}',
              500,
            );
          }
          return null;
        };

        await pumpSocialScreen(tester);

        await tester.tap(find.text('Followers'));
        await tester.pumpAndSettle();

        final camilleTile = find.ancestor(
          of: find.text('Camille.B'),
          matching: find.byType(UserListTile),
        );
        final camilleButton = find.descendant(
          of: camilleTile,
          matching: find.byType(ElevatedButton),
        );

        await tester.tap(camilleButton);
        await tester.pumpAndSettle();

        expect(find.byType(SnackBar), findsOneWidget);
        expect(
          find.text('Could not follow Camille.B. Please try again.'),
          findsOneWidget,
        );
        expectNoRawErrorText(tester, within: find.byType(SnackBar));
      },
    );
  });

  group('following and followers list filtering', () {
    Map<String, dynamic> userJson(int id, String username) => {
      'id': id,
      'username': username,
      'role': 'student',
      'created_at': '2026-01-01T00:00:00Z',
    };

    Future<void> pumpSocialScreen(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: const SocialIndexScreen(),
          onGenerateRoute: AppRoutes.generateRoute,
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      'filters Followers case-insensitively and restores full list on clear',
      (tester) async {
        await pumpSocialScreen(tester);

        await tester.tap(find.text('Followers'));
        await tester.pumpAndSettle();

        expect(find.byType(TextField), findsOneWidget);
        expect(find.byTooltip('Clear search'), findsNothing);
        expect(find.text('Camille.B'), findsOneWidget);
        expect(find.text('Marc.V'), findsOneWidget);

        await tester.enterText(find.byType(TextField), 'CAM');
        await tester.pumpAndSettle();

        expect(find.text('Camille.B'), findsOneWidget);
        expect(find.text('Marc.V'), findsNothing);
        expect(find.byIcon(Icons.clear), findsOneWidget);
        expect(find.byTooltip('Clear search'), findsOneWidget);

        await tester.tap(find.byTooltip('Clear search'));
        await tester.pumpAndSettle();

        expect(find.text('Camille.B'), findsOneWidget);
        expect(find.text('Marc.V'), findsOneWidget);
        expect(find.byTooltip('Clear search'), findsNothing);
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller?.text,
          isEmpty,
        );
      },
    );

    testWidgets(
      'filters Following case-insensitively with independent state per tab',
      (tester) async {
        MockDataService().requestOverride = (method, path) {
          if (method == 'GET' && path == '/users/1/following') {
            return http.Response(
              json.encode({
                'data': [userJson(4, 'Sarah.L'), userJson(5, 'Lucas.M')],
              }),
              200,
            );
          }
          return null;
        };

        await pumpSocialScreen(tester);

        await tester.tap(find.text('Following'));
        await tester.pumpAndSettle();

        expect(find.text('Sarah.L'), findsOneWidget);
        expect(find.text('Lucas.M'), findsOneWidget);

        await tester.enterText(find.byType(TextField), 'luc');
        await tester.pumpAndSettle();

        expect(find.text('Lucas.M'), findsOneWidget);
        expect(find.text('Sarah.L'), findsNothing);

        await tester.tap(find.text('Followers'));
        await tester.pumpAndSettle();

        expect(find.text('Camille.B'), findsOneWidget);
        expect(find.text('Marc.V'), findsOneWidget);
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller?.text,
          isEmpty,
        );

        await tester.tap(find.text('Following'));
        await tester.pumpAndSettle();

        expect(find.text('Lucas.M'), findsOneWidget);
        expect(find.text('Sarah.L'), findsNothing);

        await tester.tap(find.byTooltip('Clear search'));
        await tester.pumpAndSettle();

        expect(find.text('Sarah.L'), findsOneWidget);
        expect(find.text('Lucas.M'), findsOneWidget);
      },
    );

    testWidgets(
      'shows EmptyState when no users match on Following or Followers',
      (tester) async {
        await pumpSocialScreen(tester);

        await tester.tap(find.text('Following'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField), 'zzz');
        await tester.pumpAndSettle();

        expect(find.byType(EmptyState), findsOneWidget);
        expect(find.text('No matching users'), findsOneWidget);
        expect(find.byType(UserListTile), findsNothing);
        expect(find.byType(TextField), findsOneWidget);

        await tester.tap(find.byTooltip('Clear search'));
        await tester.pumpAndSettle();

        expect(find.byType(EmptyState), findsNothing);
        expect(find.text('Sarah.L'), findsOneWidget);

        await tester.tap(find.text('Followers'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField), 'zzz');
        await tester.pumpAndSettle();

        expect(find.byType(EmptyState), findsOneWidget);
        expect(find.text('No matching users'), findsOneWidget);
        expect(find.byType(UserListTile), findsNothing);
        expect(find.byType(TextField), findsOneWidget);
      },
    );

    testWidgets(
      'hides search input when Following or Followers list is empty',
      (tester) async {
        MockDataService().requestOverride = (method, path) {
          if (method == 'GET' &&
              (path == '/users/1/followers' || path == '/users/1/following')) {
            return http.Response(json.encode({'data': []}), 200);
          }
          return null;
        };

        await pumpSocialScreen(tester);

        await tester.tap(find.text('Following'));
        await tester.pumpAndSettle();

        expect(find.byType(EmptyState), findsOneWidget);
        expect(find.text('You are not following anyone yet.'), findsOneWidget);
        expect(find.byType(TextField), findsNothing);

        await tester.tap(find.text('Followers'));
        await tester.pumpAndSettle();

        expect(find.byType(EmptyState), findsOneWidget);
        expect(find.text('You do not have any followers yet.'), findsOneWidget);
        expect(find.byType(TextField), findsNothing);
      },
    );

    testWidgets(
      'keeps no-match EmptyState visible without overflow when keyboard is open on small screens',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        tester.view.viewInsets = const FakeViewPadding(bottom: 250);
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
          tester.view.resetViewInsets();
        });

        await tester.pumpWidget(
          MaterialApp(
            home: const SocialIndexScreen(),
            onGenerateRoute: AppRoutes.generateRoute,
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Following'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField), 'zzz');
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('No matching users'), findsOneWidget);
        expect(find.byTooltip('Clear search'), findsOneWidget);
        expect(
          tester.getBottomLeft(find.text('No matching users')).dy,
          lessThanOrEqualTo(568 - 250),
        );

        await tester.tap(find.byTooltip('Clear search'));
        await tester.pumpAndSettle();

        expect(find.text('Sarah.L'), findsOneWidget);

        await tester.tap(find.text('Followers'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField), 'zzz');
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('No matching users'), findsOneWidget);
        expect(find.byTooltip('Clear search'), findsOneWidget);
        expect(
          tester.getBottomLeft(find.text('No matching users')).dy,
          lessThanOrEqualTo(568 - 250),
        );

        tester.view.viewInsets = const FakeViewPadding(bottom: 360);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
      },
    );
  });

  group('username card in Find people tab', () {
    testWidgets(
      'displays signed-in username in an AppCard, exposes an accessible copy '
      'button, and copies username to clipboard with confirmation',
      (tester) async {
        final copiedValues = <String>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              final args = call.arguments as Map<Object?, Object?>;
              copiedValues.add(args['text'] as String);
            }
            return null;
          },
        );
        addTearDown(() {
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          );
        });

        await openFindPeople(tester);

        final usernameCard = find.ancestor(
          of: find.text('Your username'),
          matching: find.byType(AppCard),
        );
        expect(usernameCard, findsOneWidget);
        expect(
          find.descendant(of: usernameCard, matching: find.text('Robin.Doe')),
          findsOneWidget,
        );

        final copyButton = find.byTooltip('Copy username');
        expect(copyButton, findsOneWidget);
        expect(
          find.descendant(
            of: copyButton,
            matching: find.byIcon(Icons.copy_outlined),
          ),
          findsOneWidget,
        );
        final buttonSize = tester.getSize(copyButton);
        expect(buttonSize.width, greaterThanOrEqualTo(48));
        expect(buttonSize.height, greaterThanOrEqualTo(48));

        await tester.tap(copyButton);
        await tester.pumpAndSettle();

        expect(copiedValues, ['Robin.Doe']);
        expect(find.byType(SnackBar), findsOneWidget);
        expect(find.text('Username copied to clipboard'), findsOneWidget);
      },
    );

    testWidgets(
      'omits the username card without crashing when no current user is loaded',
      (tester) async {
        AuthService().clearCurrentUser();

        await openFindPeople(tester);

        expect(tester.takeException(), isNull);
        expect(find.text('Your username'), findsNothing);
        expect(find.byTooltip('Copy username'), findsNothing);
        expect(find.byType(AppCard), findsNothing);
        expect(
          find.text('Type at least 2 letters of a username.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'omits the username card without crashing when the current user has an '
      'empty username',
      (tester) async {
        MockDataService().requestOverride = (method, path) {
          if (method == 'GET' && path == '/users/me') {
            return http.Response(
              json.encode({'id': 1, 'username': '', 'role': 'student'}),
              200,
            );
          }
          return null;
        };
        await AuthService().getProfile();
        MockDataService().requestOverride = null;

        expect(AuthService().currentUser, isNotNull);
        expect(AuthService().currentUser?.username, '');

        await openFindPeople(tester);

        expect(tester.takeException(), isNull);
        expect(find.text('Your username'), findsNothing);
        expect(find.byTooltip('Copy username'), findsNothing);
        expect(find.byType(AppCard), findsNothing);
        expect(
          find.text('Type at least 2 letters of a username.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'renders username card without overflow on a 320 px screen with keyboard open',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        tester.view.viewInsets = const FakeViewPadding(bottom: 250);
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
          tester.view.resetViewInsets();
        });

        await tester.pumpWidget(
          MaterialApp(
            home: const SocialIndexScreen(),
            onGenerateRoute: AppRoutes.generateRoute,
          ),
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Find people'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Find people'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Your username'), findsOneWidget);
        expect(find.text('Robin.Doe'), findsOneWidget);
        expect(find.byTooltip('Copy username'), findsOneWidget);
      },
    );
  });
}
