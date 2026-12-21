import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_app/screens/app/admin/organization_edit.dart';
import 'package:mobile_app/services/admin_service.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';
import 'package:mobile_app/widgets/user_list_tile.dart';

void main() {
  setUp(() async {
    ApiService.mockMode = true;
    MockDataService()
      ..requestOverride = null
      ..mockRole = 'admin'
      ..setMockUserProfile(userId: 1)
      ..resetMockOrganizations();
    await AuthService().enterDemoMode();
  });

  tearDown(() {
    MockDataService()
      ..requestOverride = null
      ..mockRole = 'student'
      ..resetMockOrganizations();
    ApiService.mockMode = false;
  });

  Future<void> pumpEdit(WidgetTester tester, int organizationId) async {
    tester.view.physicalSize = const Size(900, 4000);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: AdminOrganizationEditScreen(organizationId: organizationId),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder searchField() => find.widgetWithText(TextField, 'Search by username');

  Future<void> search(WidgetTester tester, String query) async {
    await tester.enterText(searchField(), query);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
  }

  Finder managerTile(String username) => find.ancestor(
    of: find.text('Community manager'),
    matching: find.widgetWithText(UserListTile, username),
  );

  testWidgets('lists the current managers of the club', (tester) async {
    await pumpEdit(tester, 1);

    expect(find.text('Community managers'), findsOneWidget);
    expect(managerTile('Marc.V'), findsOneWidget);
  });

  testWidgets('adds a manager from the search and updates the list', (
    tester,
  ) async {
    await pumpEdit(tester, 2);
    expect(find.text('No community managers yet.'), findsOneWidget);

    await search(tester, 'ca');
    await tester.tap(find.byTooltip('Add Camille.B as manager'));
    await tester.pumpAndSettle();

    expect(find.text('Camille.B is now a community manager'), findsOneWidget);
    expect(managerTile('Camille.B'), findsOneWidget);
    expect(find.text('No community managers yet.'), findsNothing);
    final managers = await tester.runAsync(() => AdminService().getManagers(2));
    expect(managers!.map((u) => u.username), ['Camille.B']);
  });

  testWidgets('adding an existing manager shows a message, no duplicate', (
    tester,
  ) async {
    await pumpEdit(tester, 1);

    await search(tester, 'ma');
    await tester.tap(find.byTooltip('Add Marc.V as manager'));
    await tester.pumpAndSettle();

    expect(find.text('Marc.V is already a community manager'), findsOneWidget);
    expect(managerTile('Marc.V'), findsOneWidget);
    final managers = await tester.runAsync(() => AdminService().getManagers(1));
    expect(managers!.map((u) => u.username), ['Marc.V']);
  });

  testWidgets('removes a manager after confirmation', (tester) async {
    await pumpEdit(tester, 1);

    await tester.tap(find.byTooltip('Remove Marc.V'));
    await tester.pumpAndSettle();
    expect(find.text('Remove Marc.V?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(managerTile('Marc.V'), findsOneWidget);

    await tester.tap(find.byTooltip('Remove Marc.V'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Remove'));
    await tester.pumpAndSettle();

    expect(
      find.text('Marc.V is no longer a community manager'),
      findsOneWidget,
    );
    expect(managerTile('Marc.V'), findsNothing);
    expect(find.text('No community managers yet.'), findsOneWidget);
  });

  testWidgets('shows a load error with retry and a failed add', (tester) async {
    MockDataService().requestOverride = (method, path) =>
        path.endsWith('/managers') ? http.Response('error', 500) : null;
    await pumpEdit(tester, 1);
    expect(
      find.textContaining('Could not load community managers'),
      findsOneWidget,
    );
    expect(searchField(), findsNothing);

    MockDataService().requestOverride = (method, path) =>
        method == 'POST' ? http.Response('error', 500) : null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(managerTile('Marc.V'), findsOneWidget);

    await search(tester, 'sa');
    await tester.tap(find.byTooltip('Add Sarah.L as manager'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not add Sarah.L'), findsOneWidget);
    expect(managerTile('Sarah.L'), findsNothing);
  });
}
