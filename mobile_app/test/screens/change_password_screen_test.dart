import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/screens/app/profile/change_password.dart';
import 'package:mobile_app/screens/app/profile/settings.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';
import 'package:mobile_app/widgets/app_button.dart';
import 'package:mobile_app/widgets/master_container.dart';

const _jsonHeaders = {'content-type': 'application/json'};

void main() {
  // Scale the wider test font down so Settings rows do not overflow.
  Widget hostApp({required String initialRoute}) => MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: const TextScaler.linear(0.6)),
      child: child!,
    ),
    initialRoute: initialRoute,
    onGenerateRoute: AppRoutes.generateRoute,
  );

  Finder fieldByHint(String hint) => find.byWidgetPredicate(
    (widget) => widget is TextField && widget.decoration?.hintText == hint,
  );

  ElevatedButton submitButton(WidgetTester tester) => tester.widget(
    find.descendant(
      of: find.byType(AppButton),
      matching: find.byType(ElevatedButton),
    ),
  );

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    ApiService.mockMode = true;
    await AuthService().enterDemoMode();
  });

  tearDown(() async {
    await AuthService().logout();
    ApiService.mockMode = false;
  });

  group('ChangePasswordScreen', () {
    testWidgets(
      'a new password under 8 characters shows the rule and sends nothing',
      (tester) async {
        final requests = <String>[];
        MockDataService().requestOverride = (method, path) {
          requests.add('$method $path');
          return null;
        };
        addTearDown(() => MockDataService().requestOverride = null);

        await tester.pumpWidget(
          hostApp(initialRoute: AppRoutes.changePassword),
        );
        await tester.pumpAndSettle();

        await tester.enterText(fieldByHint('Current password'), 'old');
        await tester.enterText(fieldByHint('New password'), '1234567');
        await tester.enterText(fieldByHint('Confirm new password'), '1234567');
        await tester.pump();
        await tester.tap(find.byType(AppButton));
        await tester.pumpAndSettle();

        expect(
          find.text('Password must be at least 8 characters.'),
          findsOneWidget,
        );
        expect(find.byType(ChangePasswordScreen), findsOneWidget);
        expect(requests.where((r) => r.contains('/auth/password')), isEmpty);
      },
    );

    testWidgets(
      'opens from Settings and disables submit until all fields are filled and new passwords match',
      (tester) async {
        await tester.pumpWidget(hostApp(initialRoute: AppRoutes.settings));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Change Password'));
        await tester.pumpAndSettle();

        expect(find.byType(ChangePasswordScreen), findsOneWidget);
        expect(find.byType(MasterContainer), findsOneWidget);
        expect(submitButton(tester).onPressed, isNull);

        await tester.enterText(
          fieldByHint('Current password'),
          'CurrentPass123!',
        );
        await tester.pump();
        expect(submitButton(tester).onPressed, isNull);

        await tester.enterText(fieldByHint('New password'), 'NewPass456!');
        await tester.pump();
        expect(submitButton(tester).onPressed, isNull);

        await tester.enterText(
          fieldByHint('Confirm new password'),
          'Different789!',
        );
        await tester.pump();
        expect(find.text('Passwords do not match.'), findsOneWidget);
        expect(submitButton(tester).onPressed, isNull);

        await tester.enterText(
          fieldByHint('Confirm new password'),
          'NewPass456!',
        );
        await tester.pump();
        expect(find.text('Passwords do not match.'), findsNothing);
        expect(submitButton(tester).onPressed, isNotNull);
      },
    );

    testWidgets(
      'returns to Settings, shows SnackBar, and keeps user signed in on success',
      (tester) async {
        await tester.pumpWidget(hostApp(initialRoute: AppRoutes.settings));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Change Password'));
        await tester.pumpAndSettle();

        await tester.enterText(
          fieldByHint('Current password'),
          'CurrentPass123!',
        );
        await tester.enterText(fieldByHint('New password'), 'NewPass456!');
        await tester.enterText(
          fieldByHint('Confirm new password'),
          'NewPass456!',
        );
        await tester.pump();

        await tester.tap(find.byType(AppButton));
        await tester.pumpAndSettle();

        expect(find.byType(ChangePasswordScreen), findsNothing);
        expect(find.byType(ProfileSettingsScreen), findsOneWidget);
        expect(find.text('Password changed successfully.'), findsOneWidget);
        expect(ApiService().isAuthenticated, isTrue);
        expect(AuthService().currentUser, isNotNull);
        expect(
          tester.testTextInput.log.where(
            (call) =>
                call.method == 'TextInput.finishAutofillContext' &&
                call.arguments == true,
          ),
          hasLength(1),
        );
      },
    );

    testWidgets(
      'shows loading state while submitting and sends current and new passwords',
      (tester) async {
        ApiService.mockMode = false;
        final gate = Completer<http.Response>();
        Map<String, dynamic>? capturedBody;

        await http.runWithClient(
          () async {
            await tester.pumpWidget(
              hostApp(initialRoute: AppRoutes.changePassword),
            );
            await tester.pumpAndSettle();

            await tester.enterText(
              fieldByHint('Current password'),
              'OldSecret1!',
            );
            await tester.enterText(fieldByHint('New password'), 'NewSecret2!');
            await tester.enterText(
              fieldByHint('Confirm new password'),
              'NewSecret2!',
            );
            await tester.pump();

            await tester.tap(find.byType(AppButton));
            await tester.pump();

            expect(
              tester.widget<AppButton>(find.byType(AppButton)).isLoading,
              isTrue,
            );
            expect(submitButton(tester).onPressed, isNull);

            gate.complete(
              http.Response(
                json.encode({'message': 'Password updated successfully'}),
                200,
                headers: _jsonHeaders,
              ),
            );
            await tester.pumpAndSettle();
          },
          () => MockClient((request) async {
            if (request.method == 'PUT' &&
                request.url.path == '/auth/password') {
              capturedBody = json.decode(request.body) as Map<String, dynamic>;
              return gate.future;
            }
            return http.Response('', 404);
          }),
        );

        expect(capturedBody, {
          'current_password': 'OldSecret1!',
          'new_password': 'NewSecret2!',
        });
      },
    );

    testWidgets(
      'wrong current password shows the server message, keeps field values, and stays signed in',
      (tester) async {
        ApiService.mockMode = false;
        var expiredCalls = 0;
        ApiService.onSessionExpired = () => expiredCalls++;
        addTearDown(() => ApiService.onSessionExpired = null);

        await http.runWithClient(
          () async {
            await tester.pumpWidget(
              hostApp(initialRoute: AppRoutes.changePassword),
            );
            await tester.pumpAndSettle();

            await tester.enterText(
              fieldByHint('Current password'),
              'WrongPass!',
            );
            await tester.enterText(fieldByHint('New password'), 'NewPass456!');
            await tester.enterText(
              fieldByHint('Confirm new password'),
              'NewPass456!',
            );
            await tester.pump();

            await tester.tap(find.byType(AppButton));
            await tester.pumpAndSettle();

            expect(find.byType(ChangePasswordScreen), findsOneWidget);
            expect(find.text('Current password is incorrect'), findsOneWidget);
            expect(expiredCalls, 0);
            expect(ApiService().isAuthenticated, isTrue);
            expect(
              tester
                  .widget<TextField>(fieldByHint('Current password'))
                  .controller
                  ?.text,
              'WrongPass!',
            );
            expect(
              tester
                  .widget<TextField>(fieldByHint('New password'))
                  .controller
                  ?.text,
              'NewPass456!',
            );
            expect(
              tester
                  .widget<TextField>(fieldByHint('Confirm new password'))
                  .controller
                  ?.text,
              'NewPass456!',
            );
            expect(
              tester.widget<AppButton>(find.byType(AppButton)).isLoading,
              isFalse,
            );
          },
          () => MockClient((request) async {
            if (request.method == 'PUT' &&
                request.url.path == '/auth/password') {
              return http.Response(
                json.encode({'message': 'Current password is incorrect'}),
                401,
                headers: _jsonHeaders,
              );
            }
            return http.Response('', 404);
          }),
        );
      },
    );

    testWidgets(
      'opaque server error shows friendly fallback without raw exception text',
      (tester) async {
        ApiService.mockMode = false;

        await http.runWithClient(
          () async {
            await tester.pumpWidget(
              hostApp(initialRoute: AppRoutes.changePassword),
            );
            await tester.pumpAndSettle();

            await tester.enterText(
              fieldByHint('Current password'),
              'CurrentPass123!',
            );
            await tester.enterText(fieldByHint('New password'), 'NewPass456!');
            await tester.enterText(
              fieldByHint('Confirm new password'),
              'NewPass456!',
            );
            await tester.pump();

            await tester.tap(find.byType(AppButton));
            await tester.pumpAndSettle();

            expect(
              find.text('Could not change your password. Please try again.'),
              findsOneWidget,
            );
            expect(find.textContaining('Exception'), findsNothing);
          },
          () => MockClient((request) async {
            if (request.method == 'PUT' &&
                request.url.path == '/auth/password') {
              return http.Response('Bad Request', 400);
            }
            return http.Response('', 404);
          }),
        );
      },
    );

    testWidgets('ignores late response if user leaves screen mid-request', (
      tester,
    ) async {
      ApiService.mockMode = false;
      final gate = Completer<http.Response>();

      await http.runWithClient(
        () async {
          await tester.pumpWidget(
            hostApp(initialRoute: AppRoutes.changePassword),
          );
          await tester.pumpAndSettle();

          await tester.enterText(
            fieldByHint('Current password'),
            'CurrentPass123!',
          );
          await tester.enterText(fieldByHint('New password'), 'NewPass456!');
          await tester.enterText(
            fieldByHint('Confirm new password'),
            'NewPass456!',
          );
          await tester.pump();

          await tester.tap(find.byType(AppButton));
          await tester.pump();

          await tester.pumpWidget(const SizedBox());
          gate.complete(
            http.Response(
              json.encode({'message': 'Password updated successfully'}),
              200,
              headers: _jsonHeaders,
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 50));
        },
        () => MockClient((request) async {
          if (request.method == 'PUT' && request.url.path == '/auth/password') {
            return gate.future;
          }
          return http.Response('', 404);
        }),
      );

      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'does not pop Settings if success arrives during Back transition',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(0.6)),
              child: child!,
            ),
            onGenerateRoute: AppRoutes.generateRoute,
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () =>
                      Navigator.pushNamed(context, AppRoutes.settings),
                  child: const Text('Open Settings'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Settings'));
        await tester.pumpAndSettle();
        expect(find.byType(ProfileSettingsScreen), findsOneWidget);

        await tester.tap(find.text('Change Password'));
        await tester.pumpAndSettle();
        expect(find.byType(ChangePasswordScreen), findsOneWidget);

        ApiService.mockMode = false;
        final gate = Completer<http.Response>();

        await http.runWithClient(
          () async {
            await tester.enterText(
              fieldByHint('Current password'),
              'CurrentPass123!',
            );
            await tester.enterText(fieldByHint('New password'), 'NewPass456!');
            await tester.enterText(
              fieldByHint('Confirm new password'),
              'NewPass456!',
            );
            await tester.pump();

            await tester.tap(find.byType(AppButton));
            await tester.pump();

            await tester.tap(find.byTooltip('Back'));
            await tester.pump(const Duration(milliseconds: 50));

            gate.complete(
              http.Response(
                json.encode({'message': 'Password updated successfully'}),
                200,
                headers: _jsonHeaders,
              ),
            );
            await tester.pumpAndSettle();
          },
          () => MockClient((request) async {
            if (request.method == 'PUT' &&
                request.url.path == '/auth/password') {
              return gate.future;
            }
            return http.Response('', 404);
          }),
        );

        expect(find.byType(ChangePasswordScreen), findsNothing);
        expect(find.byType(ProfileSettingsScreen), findsOneWidget);
        expect(find.text('Password changed successfully.'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'leaving after a rejected password change cancels autofill instead of committing',
      (tester) async {
        await tester.pumpWidget(hostApp(initialRoute: AppRoutes.settings));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Change Password'));
        await tester.pumpAndSettle();

        ApiService.mockMode = false;

        await http.runWithClient(
          () async {
            await tester.enterText(
              fieldByHint('Current password'),
              'WrongPass!',
            );
            await tester.enterText(fieldByHint('New password'), 'NewPass456!');
            await tester.enterText(
              fieldByHint('Confirm new password'),
              'NewPass456!',
            );
            await tester.pump();

            await tester.tap(find.byType(AppButton));
            await tester.pumpAndSettle();

            expect(find.text('Current password is incorrect'), findsOneWidget);

            await tester.tap(find.byTooltip('Back'));
            await tester.pumpAndSettle();
          },
          () => MockClient((request) async {
            if (request.method == 'PUT' &&
                request.url.path == '/auth/password') {
              return http.Response(
                json.encode({'message': 'Current password is incorrect'}),
                401,
                headers: _jsonHeaders,
              );
            }
            return http.Response('', 404);
          }),
        );

        final autofillCalls = tester.testTextInput.log
            .where((call) => call.method == 'TextInput.finishAutofillContext')
            .toList();
        expect(autofillCalls, isNotEmpty);
        expect(autofillCalls.any((call) => call.arguments == true), isFalse);
        expect(autofillCalls.every((call) => call.arguments == false), isTrue);
      },
    );
  });
}
