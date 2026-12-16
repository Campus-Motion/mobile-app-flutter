import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/screens/app/admin/index.dart';
import 'package:mobile_app/screens/app/admin/proposals.dart';
import 'package:mobile_app/screens/app/profile/settings.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';

void main() {
  Widget app({String? route, Widget? home}) => MaterialApp(
    // The test font is wider than the real one; see settings_screen_test.
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: const TextScaler.linear(0.6)),
      child: child!,
    ),
    initialRoute: route,
    home: home,
    onGenerateRoute: AppRoutes.generateRoute,
  );

  void signInAs(String role) {
    setUp(() async {
      ApiService.mockMode = true;
      MockDataService().mockRole = role;
      await AuthService().enterDemoMode();
    });
    tearDown(() {
      MockDataService().mockRole = 'student';
      ApiService.mockMode = false;
    });
  }

  group('as an admin', () {
    signInAs('admin');

    testWidgets('the admin route opens the admin hub and links to proposals', (
      tester,
    ) async {
      await tester.pumpWidget(app(route: AppRoutes.admin));
      await tester.pumpAndSettle();

      expect(find.byType(AdminIndexScreen), findsOneWidget);
      expect(find.text('Club proposals'), findsOneWidget);

      await tester.tap(find.text('Club proposals'));
      await tester.pumpAndSettle();

      expect(find.byType(AdminProposalsScreen), findsOneWidget);
    });

    testWidgets('Settings links to the admin hub', (tester) async {
      await tester.pumpWidget(app(home: const ProfileSettingsScreen()));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Admin tools'));
      await tester.tap(find.text('Admin tools'));
      await tester.pumpAndSettle();

      expect(find.byType(AdminIndexScreen), findsOneWidget);
    });
  });

  group('as a user', () {
    signInAs('student');

    testWidgets('the admin route says "not authorized"', (tester) async {
      await tester.pumpWidget(app(route: AppRoutes.admin));
      await tester.pumpAndSettle();

      expect(find.byType(AdminIndexScreen), findsNothing);
      expect(
        find.text('You are not authorized to open this page.'),
        findsOneWidget,
      );
    });

    testWidgets('the admin proposals route says "not authorized"', (
      tester,
    ) async {
      await tester.pumpWidget(app(route: AppRoutes.adminProposals));
      await tester.pumpAndSettle();

      expect(find.byType(AdminProposalsScreen), findsNothing);
      expect(
        find.text('You are not authorized to open this page.'),
        findsOneWidget,
      );
    });

    testWidgets('Settings has no admin tile', (tester) async {
      await tester.pumpWidget(app(home: const ProfileSettingsScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Admin tools'), findsNothing);
    });
  });
}
