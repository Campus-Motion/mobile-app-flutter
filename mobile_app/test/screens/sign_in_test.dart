import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/screens/app/home/index.dart';
import 'package:mobile_app/screens/auth/sign_in.dart';
import 'package:mobile_app/screens/auth/welcome.dart';
import 'package:mobile_app/services/activity_draft_service.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';

const _demoButtonLabel = 'Demo Mode (Offline Bypass)';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    ActivityDraftService().setStorageForTesting(const FlutterSecureStorage());
    await ActivityDraftService().clearAll();

    ApiService.mockMode = false;
    ApiService.onSessionExpired = null;
    await ApiService().clearToken();
    AuthService().clearCurrentUser();

    MockDataService().requestOverride = null;
    MockDataService().setMockUserProfile(userId: 1);
  });

  tearDown(() async {
    MockDataService().requestOverride = null;
    MockDataService().setMockUserProfile(userId: 1);

    await ActivityDraftService().clearAll();
    await ApiService().clearToken();
    AuthService().clearCurrentUser();
    ApiService.onSessionExpired = null;
    ApiService.mockMode = false;
  });

  void configureViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  /// Hosts [screen] pushed on top of a root route so tests can verify whether
  /// sign-in clears the back stack when opening the dashboard.
  Future<void> openScreenOnStack(WidgetTester tester, Widget screen) async {
    configureViewport(tester);
    await tester.pumpWidget(
      MaterialApp(
        // The Ahem test font is wider than the real font; scale it down so
        // footer rows fit cleanly inside MasterContainer's 450 px width.
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(0.6)),
          child: child!,
        ),
        initialRoute: '/root',
        onGenerateRoute: (routeSettings) {
          if (routeSettings.name == '/root') {
            return MaterialPageRoute<void>(
              settings: routeSettings,
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(builder: (_) => screen),
                    ),
                    child: const Text('Open Screen'),
                  ),
                ),
              ),
            );
          }
          return AppRoutes.generateRoute(routeSettings);
        },
      ),
    );
    await tester.tap(find.text('Open Screen'));
    await tester.pumpAndSettle();
  }

  group('SignInScreen validation and sign-in flow', () {
    testWidgets('empty fields show validation message and send nothing', (
      tester,
    ) async {
      ApiService.mockMode = true;
      final recordedRequests = <String>[];
      MockDataService().requestOverride = (method, path) {
        recordedRequests.add('$method $path');
        return null;
      };

      await openScreenOnStack(tester, const SignInScreen());

      // Both fields empty.
      await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
      await tester.pumpAndSettle();

      expect(find.text('Please fill in all fields.'), findsOneWidget);
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(find.byType(HomeIndexScreen), findsNothing);
      expect(recordedRequests, isEmpty);
      expect(ApiService().isAuthenticated, isFalse);
      expect(AuthService().currentUser, isNull);

      // Email filled, password still empty.
      ScaffoldMessenger.of(
        tester.element(find.byType(SignInScreen)),
      ).hideCurrentSnackBar();
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), 'robin.doe@epfl.ch');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
      await tester.pumpAndSettle();

      expect(find.text('Please fill in all fields.'), findsOneWidget);
      expect(recordedRequests, isEmpty);
      expect(ApiService().isAuthenticated, isFalse);

      // Password filled, email empty.
      ScaffoldMessenger.of(
        tester.element(find.byType(SignInScreen)),
      ).hideCurrentSnackBar();
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), '');
      await tester.enterText(find.byType(TextField).at(1), 'SecretPass123!');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
      await tester.pumpAndSettle();

      expect(find.text('Please fill in all fields.'), findsOneWidget);
      expect(recordedRequests, isEmpty);
      expect(ApiService().isAuthenticated, isFalse);
      expect(AuthService().currentUser, isNull);
    });

    testWidgets(
      'valid credentials sign in and land on dashboard in mock mode',
      (tester) async {
        ApiService.mockMode = true;
        final recordedRequests = <String>[];
        MockDataService().requestOverride = (method, path) {
          recordedRequests.add('$method $path');
          return null;
        };

        await openScreenOnStack(tester, const SignInScreen());

        await tester.enterText(
          find.byType(TextField).at(0),
          'robin.doe@epfl.ch',
        );
        await tester.enterText(find.byType(TextField).at(1), 'SecretPass123!');
        await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
        await tester.pumpAndSettle();

        expect(find.byType(HomeIndexScreen), findsOneWidget);
        expect(find.byType(SignInScreen), findsNothing);
        expect(
          Navigator.of(tester.element(find.byType(HomeIndexScreen))).canPop(),
          isFalse,
        );
        expect(recordedRequests, contains('POST /auth/login'));
        expect(recordedRequests, contains('GET /users/me'));
        expect(ApiService().isAuthenticated, isTrue);
        expect(ApiService().token, MockDataService.loginToken);
        expect(AuthService().currentUser?.username, 'Robin.Doe');
        expect(
          await const FlutterSecureStorage().read(key: 'access_token'),
          MockDataService.loginToken,
        );
      },
    );

    testWidgets(
      'rejected sign-in shows friendly message, stays on screen and never falls back to demo mode',
      (tester) async {
        ApiService.mockMode = false;
        final requests = <http.Request>[];

        await openScreenOnStack(tester, const SignInScreen());

        await tester.enterText(
          find.byType(TextField).at(0),
          'robin.doe@epfl.ch',
        );
        await tester.enterText(find.byType(TextField).at(1), 'wrong-password');

        await http.runWithClient(
          () async {
            await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
            await tester.pumpAndSettle();
          },
          () => MockClient((request) async {
            requests.add(request);
            return http.Response(
              json.encode({'message': 'Invalid email or password.'}),
              401,
              headers: {'content-type': 'application/json'},
            );
          }),
        );

        expect(requests, hasLength(1));
        expect(requests.single.url.path, '/auth/login');
        expect(find.byType(SignInScreen), findsOneWidget);
        expect(find.byType(HomeIndexScreen), findsNothing);
        expect(find.text('Invalid email or password.'), findsOneWidget);
        expect(ApiService.mockMode, isFalse);
        expect(ApiService().isAuthenticated, isFalse);
        expect(ApiService().token, isNull);
        expect(AuthService().currentUser, isNull);
        expect(
          await const FlutterSecureStorage().read(key: 'access_token'),
          isNull,
        );
      },
    );

    testWidgets(
      'sign-in timeout shows friendly connection message without demo fallback',
      (tester) async {
        ApiService.mockMode = false;

        await openScreenOnStack(tester, const SignInScreen());

        await tester.enterText(
          find.byType(TextField).at(0),
          'robin.doe@epfl.ch',
        );
        await tester.enterText(find.byType(TextField).at(1), 'SecretPass123!');

        await http.runWithClient(
          () async {
            await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
            await tester.pumpAndSettle();
          },
          () => MockClient((_) async {
            throw TimeoutException('request timed out');
          }),
        );

        expect(find.byType(SignInScreen), findsOneWidget);
        expect(find.byType(HomeIndexScreen), findsNothing);
        expect(
          find.text('Could not sign in. Check your connection and try again.'),
          findsOneWidget,
        );
        expect(ApiService.mockMode, isFalse);
        expect(ApiService().isAuthenticated, isFalse);
        expect(AuthService().currentUser, isNull);
      },
    );
  });

  group('SignInScreen credential limits and cooldown', () {
    http.Response rejected(http.Request _) => http.Response(
      json.encode({'message': 'Invalid email or password.'}),
      401,
      headers: {'content-type': 'application/json'},
    );

    testWidgets(
      'fields have limits and autofill hints and keep input out of suggestions',
      (tester) async {
        await openScreenOnStack(tester, const SignInScreen());

        final widgets = tester
            .widgetList<TextField>(find.byType(TextField))
            .toList();
        expect(widgets.map((f) => f.maxLength), [254, 128]);
        expect(widgets.map((f) => f.autofillHints), [
          [AutofillHints.email],
          [AutofillHints.password],
        ]);
        for (final field in widgets) {
          expect(field.autocorrect, isFalse);
          expect(field.enableSuggestions, isFalse);
        }
        expect(
          tester
              .widget<AutofillGroup>(find.byType(AutofillGroup))
              .onDisposeAction,
          AutofillContextAction.cancel,
        );
      },
    );

    testWidgets('sends the email trimmed and the password exactly as typed', (
      tester,
    ) async {
      ApiService.mockMode = false;
      final requests = <http.Request>[];

      await openScreenOnStack(tester, const SignInScreen());
      await tester.enterText(
        find.byType(TextField).at(0),
        ' robin.doe@epfl.ch  ',
      );
      await tester.enterText(find.byType(TextField).at(1), ' pass word ');

      await http.runWithClient(
        () async {
          await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
          await tester.pumpAndSettle();
        },
        () => MockClient((request) async {
          requests.add(request);
          return rejected(request);
        }),
      );

      final body = json.decode(requests.single.body) as Map<String, dynamic>;
      expect(body['email'], 'robin.doe@epfl.ch');
      expect(body['password'], ' pass word ');
    });

    testWidgets('Back does not close the spinner while sign-in is pending', (
      tester,
    ) async {
      ApiService.mockMode = false;
      final response = Completer<http.Response>();

      await openScreenOnStack(tester, const SignInScreen());
      await tester.enterText(find.byType(TextField).at(0), 'robin.doe@epfl.ch');
      await tester.enterText(find.byType(TextField).at(1), 'wrong-password');

      await http.runWithClient(() async {
        await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
        await tester.pump();
        expect(find.byType(CircularProgressIndicator), findsOneWidget);

        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(find.byType(CircularProgressIndicator), findsOneWidget);

        response.complete(rejected(http.Request('POST', Uri())));
        await tester.pumpAndSettle();
      }, () => MockClient((request) => response.future));

      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(SignInScreen), findsOneWidget);
    });

    testWidgets(
      'Sign In waits 2 seconds after a failure and 4 seconds after a second one',
      (tester) async {
        ApiService.mockMode = false;
        var requestCount = 0;

        await openScreenOnStack(tester, const SignInScreen());
        await tester.enterText(
          find.byType(TextField).at(0),
          'robin.doe@epfl.ch',
        );
        await tester.enterText(find.byType(TextField).at(1), 'wrong-password');

        ElevatedButton button() =>
            tester.widget<ElevatedButton>(find.byType(ElevatedButton).first);

        Future<void> signIn() => http.runWithClient(
          () async {
            await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
            await tester.pumpAndSettle();
          },
          () => MockClient((request) async {
            requestCount++;
            return rejected(request);
          }),
        );

        await signIn();
        expect(find.text('Please wait...'), findsOneWidget);
        expect(button().onPressed, isNull);
        await tester.pump(const Duration(seconds: 2));
        expect(find.text('Sign In'), findsOneWidget);
        expect(button().onPressed, isNotNull);

        await signIn();
        await tester.pump(const Duration(seconds: 3));
        expect(button().onPressed, isNull);
        await tester.pump(const Duration(seconds: 1));
        expect(button().onPressed, isNotNull);
        expect(requestCount, 2);
      },
    );
  });

  Future<void> pumpScreen(WidgetTester tester, Widget screen) async {
    configureViewport(tester);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(0.6)),
          child: child!,
        ),
        home: screen,
        onGenerateRoute: AppRoutes.generateRoute,
      ),
    );
    await tester.pumpAndSettle();
  }

  group('Demo button availability gate', () {
    testWidgets(
      'is absent on SignInScreen and WelcomeScreen in release mode without MOCK_API',
      (tester) async {
        ApiService.mockMode = false;

        await pumpScreen(tester, const SignInScreen(debugBuild: false));
        expect(find.text(_demoButtonLabel), findsNothing);

        await pumpScreen(tester, const WelcomeScreen(debugBuild: false));
        expect(find.text(_demoButtonLabel), findsNothing);
      },
    );

    testWidgets(
      'is shown on SignInScreen and WelcomeScreen in release mode when MOCK_API is active',
      (tester) async {
        ApiService.mockMode = true;

        await pumpScreen(tester, const SignInScreen(debugBuild: false));
        expect(find.text(_demoButtonLabel), findsOneWidget);

        await pumpScreen(tester, const WelcomeScreen(debugBuild: false));
        expect(find.text(_demoButtonLabel), findsOneWidget);
      },
    );

    testWidgets('is shown on SignInScreen and WelcomeScreen in debug mode', (
      tester,
    ) async {
      ApiService.mockMode = false;

      await pumpScreen(tester, const SignInScreen(debugBuild: true));
      expect(find.text(_demoButtonLabel), findsOneWidget);

      await pumpScreen(tester, const WelcomeScreen(debugBuild: true));
      expect(find.text(_demoButtonLabel), findsOneWidget);
    });
  });
}
