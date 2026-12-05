import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/screens/app/profile/change_password.dart';
import 'package:mobile_app/screens/app/profile/settings.dart';
import 'package:mobile_app/services/api_service.dart';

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
  });

  tearDown(() {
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
}
