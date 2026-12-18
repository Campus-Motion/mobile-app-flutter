import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/screens/app/home/index.dart';
import 'package:mobile_app/screens/auth/sign_up.dart';
import 'package:mobile_app/services/activity_draft_service.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    ActivityDraftService().setStorageForTesting(const FlutterSecureStorage());
    await ActivityDraftService().clearAll();

    ApiService.mockMode = true;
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

  /// Hosts [SignUpScreen] pushed on top of a root route so tests can verify
  /// whether sign-up clears the back stack when opening the dashboard.
  Future<void> openSignUpOnStack(WidgetTester tester) async {
    configureViewport(tester);
    await tester.pumpWidget(
      MaterialApp(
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
                      MaterialPageRoute<void>(
                        builder: (_) => const SignUpScreen(),
                      ),
                    ),
                    child: const Text('Open Sign Up'),
                  ),
                ),
              ),
            );
          }
          return AppRoutes.generateRoute(routeSettings);
        },
      ),
    );
    await tester.tap(find.text('Open Sign Up'));
    await tester.pumpAndSettle();
    expect(find.byType(SignUpScreen), findsOneWidget);
  }

  Future<void> tapCreateAccountButton(WidgetTester tester) async {
    final checkbox = find.byType(Checkbox);
    if (tester.widget<Checkbox>(checkbox).value != true) {
      await tester.ensureVisible(checkbox);
      await tester.tap(checkbox);
      await tester.pumpAndSettle();
    }
    final button = find.widgetWithText(ElevatedButton, 'Create Account');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  group('SignUpScreen', () {
    testWidgets('empty fields show validation message and send nothing', (
      tester,
    ) async {
      final recordedRequests = <String>[];
      MockDataService().requestOverride = (method, path) {
        recordedRequests.add('$method $path');
        return null;
      };

      await openSignUpOnStack(tester);
      await tapCreateAccountButton(tester);

      expect(find.text('Please fill in all fields.'), findsOneWidget);
      expect(find.byType(SignUpScreen), findsOneWidget);
      expect(find.byType(HomeIndexScreen), findsNothing);
      expect(recordedRequests, isEmpty);
      expect(ApiService().isAuthenticated, isFalse);
      expect(AuthService().currentUser, isNull);
    });

    testWidgets(
      'mismatched password confirmation shows error and sends nothing',
      (tester) async {
        final recordedRequests = <String>[];
        MockDataService().requestOverride = (method, path) {
          recordedRequests.add('$method $path');
          return null;
        };

        await openSignUpOnStack(tester);

        final fields = find.byType(TextField);
        await tester.enterText(fields.at(0), 'Camille.B');
        await tester.enterText(fields.at(1), 'camille.b@epfl.ch');
        await tester.enterText(fields.at(2), 'CampusRun2026!');
        await tester.enterText(fields.at(3), 'DifferentPass2026!');

        await tapCreateAccountButton(tester);

        expect(find.text('Passwords do not match.'), findsOneWidget);
        expect(find.byType(SignUpScreen), findsOneWidget);
        expect(find.byType(HomeIndexScreen), findsNothing);
        expect(recordedRequests, isEmpty);
        expect(ApiService().isAuthenticated, isFalse);
        expect(AuthService().currentUser, isNull);
        expect(
          await const FlutterSecureStorage().read(key: 'access_token'),
          isNull,
        );
      },
    );

    testWidgets(
      'matching passwords create the account, sign in, and land on dashboard',
      (tester) async {
        final recordedRequests = <String>[];
        MockDataService().requestOverride = (method, path) {
          recordedRequests.add('$method $path');
          return null;
        };

        await openSignUpOnStack(tester);

        final fields = find.byType(TextField);
        await tester.enterText(fields.at(0), 'Camille.B');
        await tester.enterText(fields.at(1), 'camille.b@epfl.ch');
        await tester.enterText(fields.at(2), 'CampusRun2026!');
        await tester.enterText(fields.at(3), 'CampusRun2026!');

        await tapCreateAccountButton(tester);

        // Register runs first, then auto-login and profile fetch.
        expect(recordedRequests.take(3).toList(), [
          'POST /auth/register',
          'POST /auth/login',
          'GET /users/me',
        ]);
        expect(find.text('Welcome to Campus Motion!'), findsOneWidget);
        expect(find.byType(HomeIndexScreen), findsOneWidget);
        expect(find.byType(SignUpScreen), findsNothing);
        expect(
          Navigator.of(tester.element(find.byType(HomeIndexScreen))).canPop(),
          isFalse,
        );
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
      'failed registration shows friendly message and does not sign in',
      (tester) async {
        final recordedRequests = <String>[];
        MockDataService().requestOverride = (method, path) {
          recordedRequests.add('$method $path');
          if (method == 'POST' && path == '/auth/register') {
            return http.Response(
              json.encode({'message': 'Email is already registered.'}),
              409,
              headers: {'content-type': 'application/json'},
            );
          }
          return null;
        };

        await openSignUpOnStack(tester);

        final fields = find.byType(TextField);
        await tester.enterText(fields.at(0), 'Camille.B');
        await tester.enterText(fields.at(1), 'camille.b@epfl.ch');
        await tester.enterText(fields.at(2), 'CampusRun2026!');
        await tester.enterText(fields.at(3), 'CampusRun2026!');

        await tapCreateAccountButton(tester);

        expect(recordedRequests, ['POST /auth/register']);
        expect(find.text('Email is already registered.'), findsOneWidget);
        expect(find.byType(SignUpScreen), findsOneWidget);
        expect(find.byType(HomeIndexScreen), findsNothing);
        expect(ApiService().isAuthenticated, isFalse);
        expect(AuthService().currentUser, isNull);
      },
    );

    testWidgets('a field that breaks a sign-up rule names it and sends nothing', (
      tester,
    ) async {
      final recordedRequests = <String>[];
      MockDataService().requestOverride = (method, path) {
        recordedRequests.add('$method $path');
        return null;
      };

      await openSignUpOnStack(tester);
      final fields = find.byType(TextField);

      for (final (username, email, password, message) in [
        (
          'ab',
          'camille.b@epfl.ch',
          'CampusRun2026!',
          "Username must be 3 to 30 characters and use only letters, digits, '.' and '_'.",
        ),
        (
          'Camille.B',
          'camille.b@epfl',
          'CampusRun2026!',
          'Enter a valid email address.',
        ),
        (
          'Camille.B',
          'camille.b@epfl.ch',
          '1234567',
          'Password must be at least 8 characters.',
        ),
      ]) {
        await tester.enterText(fields.at(0), username);
        await tester.enterText(fields.at(1), email);
        await tester.enterText(fields.at(2), password);
        await tester.enterText(fields.at(3), password);
        await tapCreateAccountButton(tester);

        expect(find.text(message), findsOneWidget);
        ScaffoldMessenger.of(
          tester.element(find.byType(SignUpScreen)),
        ).hideCurrentSnackBar();
        await tester.pumpAndSettle();
      }

      expect(recordedRequests, isEmpty);
      expect(find.byType(SignUpScreen), findsOneWidget);
    });

    testWidgets(
      'credential fields stop at their limit, filter the username and keep input out of suggestions',
      (tester) async {
        await openSignUpOnStack(tester);
        final fields = find.byType(TextField);

        await tester.enterText(fields.at(0), 'jean d-2');
        expect(
          tester.widget<TextField>(fields.at(0)).controller!.text,
          'jeand2',
        );
        await tester.enterText(fields.at(0), 'a' * 40);
        expect(
          tester.widget<TextField>(fields.at(0)).controller!.text,
          'a' * 30,
        );
        await tester.enterText(fields.at(2), 'p' * 140);
        expect(
          tester.widget<TextField>(fields.at(2)).controller!.text,
          'p' * 128,
        );

        final widgets = tester.widgetList<TextField>(fields).toList();
        expect(widgets.map((f) => f.maxLength), [30, 254, 128, 128]);
        for (final field in widgets) {
          expect(field.autocorrect, isFalse);
          expect(field.enableSuggestions, isFalse);
          expect(field.autofillHints, isNotEmpty);
        }
        expect(
          tester
              .widget<AutofillGroup>(find.byType(AutofillGroup))
              .onDisposeAction,
          AutofillContextAction.cancel,
        );

        await tester.enterText(fields.at(1), ' camille.b@epfl.ch ');
        expect(
          tester.widget<TextField>(fields.at(1)).controller!.text,
          'camille.b@epfl.ch',
        );
      },
    );

    testWidgets('locks the fields while the account is being created', (
      tester,
    ) async {
      ApiService.mockMode = false;
      final response = Completer<http.Response>();

      await openSignUpOnStack(tester);
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'Camille.B');
      await tester.enterText(fields.at(1), 'camille.b@epfl.ch');
      await tester.enterText(fields.at(2), 'CampusRun2026!');
      await tester.enterText(fields.at(3), 'CampusRun2026!');

      await http.runWithClient(() async {
        final checkbox = find.byType(Checkbox);
        await tester.ensureVisible(checkbox);
        await tester.tap(checkbox);
        await tester.pumpAndSettle();
        final button = find.widgetWithText(ElevatedButton, 'Create Account');
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pump();

        for (final field in tester.widgetList<TextField>(fields)) {
          expect(field.enabled, isFalse);
        }

        response.complete(
          http.Response(
            json.encode({'message': 'Email is already registered.'}),
            409,
            headers: {'content-type': 'application/json'},
          ),
        );
        await tester.pumpAndSettle();
      }, () => MockClient((_) => response.future));

      for (final field in tester.widgetList<TextField>(fields)) {
        expect(field.enabled, isTrue);
      }
    });

    testWidgets('sends the email trimmed and the password exactly as typed', (
      tester,
    ) async {
      ApiService.mockMode = false;
      final requests = <http.Request>[];

      await openSignUpOnStack(tester);
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'Camille.B');
      await tester.enterText(fields.at(1), '  camille.b@epfl.ch ');
      await tester.enterText(fields.at(2), ' Campus Run 26 ');
      await tester.enterText(fields.at(3), ' Campus Run 26 ');

      await http.runWithClient(
        () => tapCreateAccountButton(tester),
        () => MockClient((request) async {
          requests.add(request);
          return http.Response(
            json.encode({'message': 'Email is already registered.'}),
            409,
            headers: {'content-type': 'application/json'},
          );
        }),
      );

      expect(requests, hasLength(1));
      final body = json.decode(requests.single.body) as Map<String, dynamic>;
      expect(body['email'], 'camille.b@epfl.ch');
      expect(body['password'], ' Campus Run 26 ');
    });
  });
}
