import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/main.dart';
import 'package:mobile_app/screens/app/activity/details.dart';
import 'package:mobile_app/screens/app/activity/index.dart';
import 'package:mobile_app/screens/app/activity/record.dart';
import 'package:mobile_app/screens/app/events/details.dart';
import 'package:mobile_app/screens/app/feed/index.dart';
import 'package:mobile_app/screens/app/heatmap/index.dart';
import 'package:mobile_app/screens/app/home/index.dart';
import 'package:mobile_app/screens/app/profile/change_password.dart';
import 'package:mobile_app/screens/app/profile/edit.dart';
import 'package:mobile_app/screens/app/profile/index.dart';
import 'package:mobile_app/screens/app/profile/settings.dart';
import 'package:mobile_app/screens/app/social/index.dart';
import 'package:mobile_app/screens/app/social/user_profile.dart';
import 'package:mobile_app/screens/auth/sign_in.dart';
import 'package:mobile_app/screens/auth/sign_up.dart';
import 'package:mobile_app/screens/auth/welcome.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/widgets/master_container.dart';

void main() {
  setUp(() async {
    ApiService.mockMode = true;
    await AuthService().enterDemoMode();
  });

  tearDown(() async {
    await AuthService().logout();
    ApiService.mockMode = false;
  });

  group('AppRoutes', () {
    final routeExpectations = <String, Type>{
      AppRoutes.login: WelcomeScreen,
      AppRoutes.signup: SignUpScreen,
      AppRoutes.signin: SignInScreen,
      AppRoutes.dashboard: HomeIndexScreen,
      AppRoutes.trail: ActivityIndexScreen,
      AppRoutes.recordActivity: ActivityRecordScreen,
      AppRoutes.social: SocialIndexScreen,
      AppRoutes.profile: ProfileIndexScreen,
      AppRoutes.userProfile: UserProfileScreen,
      AppRoutes.editProfile: ProfileEditScreen,
      AppRoutes.settings: ProfileSettingsScreen,
      AppRoutes.changePassword: ChangePasswordScreen,
      AppRoutes.feed: FeedIndexScreen,
      AppRoutes.eventDetails: EventDetailsScreen,
      AppRoutes.activityDetails: ActivityDetailsScreen,
      AppRoutes.heatmaps: HeatmapScreen,
    };

    test('all route constants start with /', () {
      for (final route in routeExpectations.keys) {
        expect(
          route.startsWith('/'),
          isTrue,
          reason: 'Expected route "$route" to start with "/"',
        );
      }
    });

    test(
      'every AppRoutes constant resolves to its screen and not the fallback',
      () {
        final context = _DummyBuildContext();
        for (final entry in routeExpectations.entries) {
          final route = AppRoutes.generateRoute(
            RouteSettings(
              name: entry.key,
              arguments:
                  (entry.key == AppRoutes.eventDetails ||
                      entry.key == AppRoutes.activityDetails)
                  ? 101
                  : null,
            ),
          );

          expect(route, isA<MaterialPageRoute<dynamic>>());
          final pageRoute = route as MaterialPageRoute<dynamic>;
          final builtWidget = pageRoute.builder(context);

          expect(builtWidget.runtimeType, entry.value);
        }
      },
    );

    testWidgets(
      'unknown route fallback uses MasterContainer and navigates back to dashboard',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            initialRoute: '/unknown-route',
            onGenerateRoute: AppRoutes.generateRoute,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(MasterContainer), findsOneWidget);
        expect(
          find.text('No route defined for /unknown-route'),
          findsOneWidget,
        );
        expect(find.text('Back to dashboard'), findsOneWidget);

        await tester.tap(find.text('Back to dashboard'));
        await tester.pumpAndSettle();

        expect(find.byType(HomeIndexScreen), findsOneWidget);
      },
    );

    test(
      'parses /users/<id> routes and handles malformed percent-encoding',
      () {
        expect(AppRoutes.isUserProfileRoute('/users/2'), isTrue);
        expect(AppRoutes.isUserProfileRoute('/users/2/'), isTrue);
        expect(AppRoutes.isUserProfileRoute('/users/2?ref=share'), isTrue);
        expect(AppRoutes.isUserProfileRoute('/users/%FF'), isFalse);
        expect(AppRoutes.parseUserProfileId('/users/2'), 2);
        expect(AppRoutes.parseUserProfileId('/users/2/'), 2);
        expect(AppRoutes.parseUserProfileId('/users/2?ref=share'), 2);
        expect(AppRoutes.parseUserProfileId('/users/abc'), isNull);
        expect(AppRoutes.parseUserProfileId('/users/0'), isNull);
        expect(AppRoutes.parseUserProfileId('/users/%FF'), isNull);
        expect(AppRoutes.userProfilePath(2), '/users/2');
      },
    );

    test(
      'resolves /users/<id> for another user, own user, and signed out without global state',
      () async {
        final context = _DummyBuildContext();

        // Another member (user 2) while signed in as user 1
        final otherRoute =
            AppRoutes.generateRoute(const RouteSettings(name: '/users/2'))
                as MaterialPageRoute<dynamic>;
        final otherWidget = otherRoute.builder(context);
        expect(otherWidget, isA<UserProfileScreen>());
        expect((otherWidget as UserProfileScreen).userId, 2);

        // Own link (user 1) redirects to ProfileIndexScreen
        final ownRoute =
            AppRoutes.generateRoute(const RouteSettings(name: '/users/1'))
                as MaterialPageRoute<dynamic>;
        expect(ownRoute.builder(context), isA<ProfileIndexScreen>());

        // Signed out redirects to SignInScreen with postAuthRoute bound locally
        await AuthService().logout();
        final signedOutRoute =
            AppRoutes.generateRoute(const RouteSettings(name: '/users/2'))
                as MaterialPageRoute<dynamic>;
        final signInWidget = signedOutRoute.builder(context);
        expect(signInWidget, isA<SignInScreen>());
        expect((signInWidget as SignInScreen).postAuthRoute, '/users/2');

        // A separate direct SignInScreen does not inherit the earlier link
        final plainSignInRoute =
            AppRoutes.generateRoute(const RouteSettings(name: AppRoutes.signin))
                as MaterialPageRoute<dynamic>;
        final plainSignIn = plainSignInRoute.builder(context) as SignInScreen;
        expect(plainSignIn.postAuthRoute, isNull);

        // SignUpScreen accepts only validated user-profile postAuthRoute args
        final signUpWithProfile =
            AppRoutes.generateRoute(
                  const RouteSettings(
                    name: AppRoutes.signup,
                    arguments: '/users/2',
                  ),
                )
                as MaterialPageRoute<dynamic>;
        expect(
          (signUpWithProfile.builder(context) as SignUpScreen).postAuthRoute,
          '/users/2',
        );

        final signUpWithOther =
            AppRoutes.generateRoute(
                  const RouteSettings(
                    name: AppRoutes.signup,
                    arguments: '/settings',
                  ),
                )
                as MaterialPageRoute<dynamic>;
        expect(
          (signUpWithOther.builder(context) as SignUpScreen).postAuthRoute,
          isNull,
        );
      },
    );

    test(
      'resolveInitialRoute handles malformed percent-encoded profile route',
      () async {
        await AuthService().logout();
        final route = await resolveInitialRoute(requestedRoute: '/users/%FF');
        expect(route, AppRoutes.login);
      },
    );

    testWidgets('MyApp preserves a non-dashboard initialRoute when signed in', (
      tester,
    ) async {
      await tester.pumpWidget(const MyApp(initialRoute: AppRoutes.profile));
      await tester.pumpAndSettle();

      expect(find.byType(ProfileIndexScreen), findsOneWidget);
    });

    test('tab routes fall back to MaterialPageRoute without valid origin', () {
      for (final tabRoute in [
        AppRoutes.dashboard,
        AppRoutes.trail,
        AppRoutes.social,
        AppRoutes.profile,
      ]) {
        final noArgs = AppRoutes.generateRoute(RouteSettings(name: tabRoute));
        expect(noArgs, isA<MaterialPageRoute<dynamic>>());
        expect(noArgs.settings.name, tabRoute);

        final invalidArgs = AppRoutes.generateRoute(
          RouteSettings(name: tabRoute, arguments: -1),
        );
        expect(invalidArgs, isA<MaterialPageRoute<dynamic>>());
      }

      final sameTab = AppRoutes.generateRoute(
        const RouteSettings(name: AppRoutes.social, arguments: 2),
      );
      expect(sameTab, isA<MaterialPageRoute<dynamic>>());
    });

    test('AppRoutes.trail passes initialTabIndex from TrailRouteArguments', () {
      final context = _DummyBuildContext();

      final withoutArgs =
          AppRoutes.generateRoute(const RouteSettings(name: AppRoutes.trail))
              as MaterialPageRoute<dynamic>;
      expect(
        (withoutArgs.builder(context) as ActivityIndexScreen).initialTabIndex,
        0,
      );

      final withDefaultArgs =
          AppRoutes.generateRoute(
                const RouteSettings(
                  name: AppRoutes.trail,
                  arguments: TrailRouteArguments(),
                ),
              )
              as MaterialPageRoute<dynamic>;
      expect(
        (withDefaultArgs.builder(context) as ActivityIndexScreen)
            .initialTabIndex,
        0,
      );

      final withTabIndex =
          AppRoutes.generateRoute(
                const RouteSettings(
                  name: AppRoutes.trail,
                  arguments: TrailRouteArguments(initialTabIndex: 1),
                ),
              )
              as MaterialPageRoute<dynamic>;
      expect(
        (withTabIndex.builder(context) as ActivityIndexScreen).initialTabIndex,
        1,
      );

      final withFromTabIndex =
          AppRoutes.generateRoute(
                const RouteSettings(name: AppRoutes.trail, arguments: 2),
              )
              as MaterialPageRoute<dynamic>;
      expect(
        (withFromTabIndex.builder(context) as ActivityIndexScreen)
            .initialTabIndex,
        0,
      );
    });

    testWidgets(
      'tab transitions slide from right when moving right and from left when moving left',
      (tester) async {
        await tester.pumpWidget(const MyApp(initialRoute: AppRoutes.dashboard));
        await tester.pumpAndSettle();

        expect(find.byType(HomeIndexScreen), findsOneWidget);

        // Move right: Home (0) -> Social (2)
        await tester.tap(find.text('Social'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        final rightSlide = tester.widget<SlideTransition>(
          find.ancestor(
            of: find.byType(SocialIndexScreen),
            matching: find.byType(SlideTransition),
          ),
        );
        expect(rightSlide.position.value.dx, greaterThan(0));
        expect(rightSlide.position.value.dy, 0);

        final homeExitSlide = tester.widget<SlideTransition>(
          find.ancestor(
            of: find.byType(HomeIndexScreen),
            matching: find.byType(SlideTransition),
          ),
        );
        expect(homeExitSlide.position.value.dx, lessThan(0));
        expect(homeExitSlide.position.value.dy, 0);

        await tester.pumpAndSettle();
        expect(find.byType(SocialIndexScreen), findsOneWidget);

        // Move left: Social (2) -> Home (0)
        await tester.tap(find.text('Home'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        final leftSlide = tester.widget<SlideTransition>(
          find.ancestor(
            of: find.byType(HomeIndexScreen),
            matching: find.byType(SlideTransition),
          ),
        );
        expect(leftSlide.position.value.dx, lessThan(0));
        expect(leftSlide.position.value.dy, 0);

        final socialExitSlide = tester.widget<SlideTransition>(
          find.ancestor(
            of: find.byType(SocialIndexScreen),
            matching: find.byType(SlideTransition),
          ),
        );
        expect(socialExitSlide.position.value.dx, greaterThan(0));
        expect(socialExitSlide.position.value.dy, 0);

        await tester.pumpAndSettle();
        expect(find.byType(HomeIndexScreen), findsOneWidget);
      },
    );
  });
}

class _DummyBuildContext implements BuildContext {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
