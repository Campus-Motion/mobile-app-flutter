import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/screens/app/profile/change_password.dart';
import 'package:mobile_app/screens/app/profile/settings.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';
import 'package:mobile_app/widgets/error_state.dart';

void main() {
  // The test font is wider than the real one; scale it down so the existing
  // rows fit and layout overflow is not reported.
  Widget host(Widget home) => MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: const TextScaler.linear(0.6)),
      child: child!,
    ),
    onGenerateRoute: AppRoutes.generateRoute,
    home: home,
  );

  setUp(() {
    ApiService.mockMode = true;
    MockDataService().requestOverride = null;
  });

  tearDown(() {
    MockDataService().requestOverride = null;
    ApiService.mockMode = false;
  });

  testWidgets(
    'Settings shows working Account row and no control that does nothing',
    (tester) async {
      await tester.pumpWidget(host(const ProfileSettingsScreen()));
      await tester.pumpAndSettle();

      expect(find.text('ACCOUNT'), findsOneWidget);
      expect(find.text('Change Password'), findsOneWidget);
      expect(find.text('SPORT PREFERENCES'), findsOneWidget);
      expect(find.text('PRIVACY & DATA'), findsOneWidget);
      expect(find.text('Add your club'), findsOneWidget);
      expect(find.text('Change Email/Password'), findsNothing);
      expect(find.text('Connect Devices'), findsNothing);

      await tester.tap(find.text('Change Password'));
      await tester.pumpAndSettle();

      expect(find.byType(ChangePasswordScreen), findsOneWidget);
    },
  );

  testWidgets(
    'shows ErrorState with retry, hides preference controls, and sends no PUT or POST when preferences fail to load',
    (tester) async {
      final writes = <String>[];
      var failPreferences = true;

      MockDataService().requestOverride = (method, path) {
        if (method == 'PUT' || method == 'POST') {
          writes.add('$method $path');
        }
        if (failPreferences &&
            method == 'GET' &&
            path == '/users/me/preferences') {
          return http.Response('{"detail":"server error"}', 500);
        }
        return null;
      };

      await tester.pumpWidget(host(const ProfileSettingsScreen()));
      await tester.pumpAndSettle();

      expect(find.byType(ErrorState), findsOneWidget);
      expect(
        find.text('Could not load your preferences. Please try again.'),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsOneWidget);
      expect(
        find.text('Failed to load preferences. Using defaults.'),
        findsNothing,
      );

      // No editable preference controls are rendered while load failed.
      expect(find.byType(SwitchListTile), findsNothing);
      expect(find.byType(Slider), findsNothing);
      expect(find.byType(DropdownButton<String>), findsNothing);

      // Account, GDPR privacy controls, and Log Out stay reachable.
      expect(find.text('Change Password'), findsOneWidget);
      expect(find.text('Delete Health Data'), findsOneWidget);
      expect(find.text('Delete Account'), findsOneWidget);
      expect(find.text('Log Out'), findsOneWidget);

      expect(writes, isEmpty);

      // Once the endpoint recovers, tapping Retry loads the real values.
      failPreferences = false;
      await tester.ensureVisible(find.text('Retry'));
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.byType(ErrorState), findsNothing);
      expect(find.byType(SwitchListTile), findsNWidgets(2));
      expect(find.text('Max Distance: 15.0 km'), findsOneWidget);
      final newSportsSwitch = tester.widget<SwitchListTile>(
        find.widgetWithText(SwitchListTile, 'Open to New Sports'),
      );
      expect(newSportsSwitch.value, isTrue);
      expect(writes, isEmpty);
    },
  );
}
