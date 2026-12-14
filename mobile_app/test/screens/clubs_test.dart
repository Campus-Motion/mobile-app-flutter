import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/screens/app/organizations/clubs_tab.dart';
import 'package:mobile_app/screens/app/organizations/details.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';

void main() {
  final mock = MockDataService();

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    await AuthService().enterDemoMode();
    mock.resetMockOrganizations();
  });

  tearDown(() async {
    mock
      ..requestOverride = null
      ..resetMockOrganizations();
    await ApiService().clearToken();
    ApiService.mockMode = false;
  });

  Future<void> pump(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: home),
        onGenerateRoute: AppRoutes.generateRoute,
      ),
    );
    await tester.pumpAndSettle();
  }

  group('Clubs tab', () {
    testWidgets('lists followed clubs first and hides paused clubs', (
      tester,
    ) async {
      await pump(tester, const ClubsTab());

      expect(find.text('Clubs you follow'), findsOneWidget);
      expect(find.text('All clubs'), findsOneWidget);
      // Followed and in the directory.
      expect(find.text('Lakeside Runners'), findsNWidgets(2));
      expect(find.text('Campus Road Cycling'), findsOneWidget);
      expect(find.text('Leman Triathlon Club'), findsNothing);
    });

    testWidgets('searches after a pause in typing', (tester) async {
      await pump(tester, const ClubsTab());

      await tester.enterText(find.byType(TextField), 'cycl');
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Lakeside Runners'), findsNWidgets(2));

      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(find.text('Clubs you follow'), findsNothing);
      expect(find.text('Lakeside Runners'), findsNothing);
      expect(find.text('Campus Road Cycling'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(find.text('No clubs match "zzz"'), findsOneWidget);
    });

    testWidgets('follow, then unfollow, updates the sections and count', (
      tester,
    ) async {
      await pump(tester, const ClubsTab());

      await tester.tap(find.text('Follow'));
      await tester.pumpAndSettle();
      expect(find.text('Campus Road Cycling'), findsNWidgets(2));
      expect(find.text('Cycle · 28 followers'), findsNWidgets(2));

      await tester.tap(find.text('Following').last);
      await tester.pumpAndSettle();
      expect(find.text('Campus Road Cycling'), findsOneWidget);
      expect(find.text('Cycle · 27 followers'), findsOneWidget);
    });

    testWidgets('a failed follow rolls back with a message', (tester) async {
      mock.requestOverride = (method, path) =>
          method == 'POST' && path == '/organizations/2/followers'
          ? http.Response('{"message": "Try again later"}', 400)
          : null;
      await pump(tester, const ClubsTab());

      await tester.tap(find.text('Follow'));
      await tester.pumpAndSettle();

      expect(find.text('Try again later'), findsOneWidget);
      expect(find.text('Follow'), findsOneWidget);
      expect(find.text('Cycle · 27 followers'), findsOneWidget);
    });

    testWidgets('shows an error with retry when clubs cannot load', (
      tester,
    ) async {
      mock.requestOverride = (method, path) => path == '/organizations'
          ? http.Response('{"message": "Server error"}', 500)
          : null;
      await pump(tester, const ClubsTab());
      expect(find.text('Clubs are unavailable right now.'), findsOneWidget);

      mock.requestOverride = null;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Campus Road Cycling'), findsOneWidget);
    });

    testWidgets('the follow state matches after the club page', (tester) async {
      await pump(tester, const ClubsTab());

      await tester.tap(find.text('Campus Road Cycling'));
      await tester.pumpAndSettle();
      expect(find.byType(OrganizationDetailsScreen), findsOneWidget);
      await tester.tap(find.text('Follow'));
      await tester.pumpAndSettle();
      expect(find.text('Lausanne · 28 followers'), findsOneWidget);

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Campus Road Cycling'), findsNWidgets(2));
    });
  });

  group('Club page', () {
    Widget page(int? id) => OrganizationDetailsScreen(organizationId: id);

    testWidgets('shows the club, its link and upcoming events', (tester) async {
      await pump(tester, page(1));

      expect(find.text('Lakeside Runners'), findsOneWidget);
      expect(find.text('View on Strava'), findsOneWidget);
      expect(find.text('Following'), findsOneWidget);
      expect(find.text('Thursday Lake Run'), findsOneWidget);
      expect(find.text('Sunday Long Run'), findsOneWidget);
      // Hidden event.
      expect(find.text('Track Session (cancelled)'), findsNothing);
    });

    testWidgets('a missing id shows an error, not a crash', (tester) async {
      await pump(tester, page(null));
      expect(find.text('This club could not be found.'), findsOneWidget);
    });

    testWidgets('a paused club shows the server message', (tester) async {
      await pump(tester, page(3));
      expect(find.text('Organization not found'), findsOneWidget);
    });
  });
}
