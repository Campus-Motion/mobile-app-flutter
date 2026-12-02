import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/screens/auth/demo_mode_button.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';

const _label = 'Demo Mode (Offline Bypass)';

Widget _host(Widget child) => MaterialApp(
  home: Scaffold(body: child),
  onGenerateRoute: (settings) => MaterialPageRoute(
    settings: settings,
    builder: (_) => Scaffold(body: Text('route:${settings.name}')),
  ),
);

void main() {
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    ApiService.mockMode = false;
    AppRoutes.clearPendingRoute();
    await ApiService().clearToken();
  });

  tearDown(() async {
    AppRoutes.clearPendingRoute();
    await ApiService().clearToken();
    ApiService.mockMode = false;
  });

  group('DemoModeButton', () {
    testWidgets('is hidden in a release build without mock mode', (
      tester,
    ) async {
      await tester.pumpWidget(_host(const DemoModeButton(debugBuild: false)));

      expect(find.text(_label), findsNothing);
    });

    testWidgets('is shown in a release build launched with mock mode', (
      tester,
    ) async {
      ApiService.mockMode = true;
      await tester.pumpWidget(_host(const DemoModeButton(debugBuild: false)));

      expect(find.text(_label), findsOneWidget);
    });

    testWidgets('is shown in a debug build', (tester) async {
      await tester.pumpWidget(_host(const DemoModeButton(debugBuild: true)));

      expect(find.text(_label), findsOneWidget);
    });

    testWidgets('signs in as the demo user and opens the dashboard', (
      tester,
    ) async {
      await tester.pumpWidget(_host(const DemoModeButton(debugBuild: true)));

      await tester.tap(find.text(_label));
      await tester.pumpAndSettle();

      expect(find.text('route:/dashboard'), findsOneWidget);
      expect(AuthService().currentUser?.username, 'Robin.Doe');
    });

    testWidgets('continues to a pending post-auth route when one is queued', (
      tester,
    ) async {
      AppRoutes.setPendingRoute('/users/2');
      await tester.pumpWidget(_host(const DemoModeButton(debugBuild: true)));

      await tester.tap(find.text(_label));
      await tester.pumpAndSettle();

      expect(find.text('route:/users/2'), findsOneWidget);
      expect(AppRoutes.pendingRoute, isNull);
    });
  });

  group('AuthService.login', () {
    test('shows the server message and never enters demo mode when the '
        'credentials are rejected', () async {
      await AuthService().logout();

      await expectLater(
        http.runWithClient(
          () => AuthService().login('a@epfl.ch', 'wrong'),
          () => MockClient(
            (_) async => http.Response(
              '{"message":"Wrong email or password"}',
              401,
              headers: {'content-type': 'application/json'},
            ),
          ),
        ),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('Wrong email or password'),
          ),
        ),
      );

      expect(ApiService.mockMode, isFalse);
      expect(AuthService().currentUser, isNull);
      expect(ApiService().isAuthenticated, isFalse);
    });
  });
}
