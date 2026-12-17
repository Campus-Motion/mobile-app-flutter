import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/screens/app/admin/index.dart';
import 'package:mobile_app/screens/app/admin/organization_edit.dart';
import 'package:mobile_app/screens/app/admin/organizations.dart';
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
      MockDataService()
        ..mockRole = role
        ..resetMockOrganizations();
      await AuthService().enterDemoMode();
    });
    tearDown(() {
      MockDataService()
        ..mockRole = 'student'
        ..resetMockOrganizations();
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
      expect(find.text('Partner clubs'), findsOneWidget);

      await tester.tap(find.text('Club proposals'));
      await tester.pumpAndSettle();
      expect(find.byType(AdminProposalsScreen), findsOneWidget);
    });

    testWidgets('the admin hub links to Partner clubs', (tester) async {
      await tester.pumpWidget(app(route: AppRoutes.admin));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Partner clubs'));
      await tester.pumpAndSettle();
      expect(find.byType(AdminOrganizationsScreen), findsOneWidget);
    });

    testWidgets('Settings links to the admin hub', (tester) async {
      await tester.pumpWidget(app(home: const ProfileSettingsScreen()));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Admin tools'));
      await tester.tap(find.text('Admin tools'));
      await tester.pumpAndSettle();

      expect(find.byType(AdminIndexScreen), findsOneWidget);
    });

    testWidgets('the admin edit route opens with an int id argument', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.pushNamed(
                context,
                AppRoutes.adminOrganizationEdit,
                arguments: 1,
              ),
              child: const Text('Open edit'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open edit'));
      await tester.pumpAndSettle();

      expect(find.byType(AdminOrganizationEditScreen), findsOneWidget);
      expect(find.text('Lakeside Runners'), findsOneWidget);
    });
  });

  group('as a user', () {
    signInAs('student');

    testWidgets('all admin routes say "not authorized"', (tester) async {
      for (final route in [
        AppRoutes.admin,
        AppRoutes.adminProposals,
        AppRoutes.adminOrganizations,
        AppRoutes.adminOrganizationEdit,
      ]) {
        await tester.pumpWidget(app(route: route));
        await tester.pumpAndSettle();

        expect(find.byType(AdminIndexScreen), findsNothing);
        expect(find.byType(AdminProposalsScreen), findsNothing);
        expect(find.byType(AdminOrganizationsScreen), findsNothing);
        expect(find.byType(AdminOrganizationEditScreen), findsNothing);
        expect(
          find.text('You are not authorized to open this page.'),
          findsOneWidget,
          reason: route,
        );
      }
    });

    testWidgets('Settings has no admin tile', (tester) async {
      await tester.pumpWidget(app(home: const ProfileSettingsScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Admin tools'), findsNothing);
    });
  });
}
