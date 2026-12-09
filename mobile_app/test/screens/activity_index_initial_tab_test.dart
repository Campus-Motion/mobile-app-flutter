import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/screens/app/activity/index.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';

void main() {
  void usePhoneViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    ApiService.mockMode = true;
    await AuthService().enterDemoMode();
  });

  tearDown(() async {
    await AuthService().logout();
    ApiService.mockMode = false;
  });

  group('ActivityIndexScreen initialTabIndex', () {
    testWidgets('defaults to Activities tab (index 0)', (tester) async {
      usePhoneViewport(tester);

      await tester.pumpWidget(
        const MaterialApp(
          home: ActivityIndexScreen(),
          onGenerateRoute: AppRoutes.generateRoute,
        ),
      );
      await tester.pumpAndSettle();

      final tabBar = tester.widget<TabBar>(find.byType(TabBar));
      expect(tabBar.controller?.index, 0);
      expect(find.byType(FloatingActionButton), findsOneWidget);
    });

    testWidgets('opens directly on Events tab when initialTabIndex is 1', (
      tester,
    ) async {
      usePhoneViewport(tester);

      await tester.pumpWidget(
        const MaterialApp(
          home: ActivityIndexScreen(initialTabIndex: 1),
          onGenerateRoute: AppRoutes.generateRoute,
        ),
      );
      await tester.pumpAndSettle();

      final tabBar = tester.widget<TabBar>(find.byType(TabBar));
      expect(tabBar.controller?.index, 1);
      expect(find.text('My Enrolled Group Events'), findsOneWidget);
      expect(find.byType(FloatingActionButton), findsNothing);
    });

    testWidgets('falls back to index 0 for out-of-range initialTabIndex', (
      tester,
    ) async {
      usePhoneViewport(tester);

      for (final invalidIndex in [-1, 99]) {
        await tester.pumpWidget(
          MaterialApp(
            home: ActivityIndexScreen(initialTabIndex: invalidIndex),
            onGenerateRoute: AppRoutes.generateRoute,
          ),
        );
        await tester.pumpAndSettle();

        final tabBar = tester.widget<TabBar>(find.byType(TabBar));
        expect(tabBar.controller?.index, 0);
        expect(find.byType(FloatingActionButton), findsOneWidget);
      }
    });
  });
}
