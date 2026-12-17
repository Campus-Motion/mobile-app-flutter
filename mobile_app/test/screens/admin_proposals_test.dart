import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_app/models/organization_proposal.dart';
import 'package:mobile_app/screens/app/admin/proposal_detail_sheet.dart';
import 'package:mobile_app/screens/app/admin/proposals.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';
import 'package:mobile_app/widgets/app_button.dart';

void main() {
  final mock = MockDataService();

  setUp(() async {
    ApiService.mockMode = true;
    mock
      ..requestOverride = null
      ..mockRole = 'admin'
      ..setMockUserProfile(userId: 1)
      ..resetMockOrganizations();
    await AuthService().enterDemoMode();
  });

  tearDown(() {
    mock
      ..requestOverride = null
      ..mockRole = 'student'
      ..resetMockOrganizations();
    ApiService.mockMode = false;
  });

  Future<void> pumpScreen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(const MaterialApp(home: AdminProposalsScreen()));
    await tester.pumpAndSettle();
  }

  test('extracts numeric Strava club ID from club links only', () {
    expect(
      ProposalDetailSheet.extractStravaClubId(
        'https://www.strava.com/clubs/123456',
      ),
      '123456',
    );
    expect(
      ProposalDetailSheet.extractStravaClubId('https://strava.com/clubs/7890/'),
      '7890',
    );
    expect(
      ProposalDetailSheet.extractStravaClubId(
        'https://www.strava.com/clubs/dorigny-cycling-club',
      ),
      isNull,
    );
  });

  testWidgets('displays proposals by tab and opens detail sheet', (
    tester,
  ) async {
    await pumpScreen(tester);

    expect(find.text('Dorigny Cycling Club'), findsOneWidget);
    expect(find.text('Lausanne Trail Runners'), findsOneWidget);
    expect(find.text('Night Riders'), findsNothing);

    await tester.tap(find.text('Dorigny Cycling Club'));
    await tester.pumpAndSettle();

    expect(find.text('Alex Martin'), findsOneWidget);
    expect(find.text('alex.martin@epfl.ch'), findsOneWidget);
    expect(
      find.text('https://www.strava.com/clubs/dorigny-cycling-club'),
      findsOneWidget,
    );
    expect(find.text('View on Strava'), findsOneWidget);
    expect(find.byType(Checkbox), findsOneWidget);
    expect(find.text('Approve'), findsOneWidget);
    expect(find.text('Reject'), findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Approved'));
    await tester.pumpAndSettle();
    expect(find.text('No approved proposals'), findsOneWidget);

    await tester.tap(find.text('Rejected'));
    await tester.pumpAndSettle();
    expect(find.text('Night Riders'), findsOneWidget);

    await tester.tap(find.text('Night Riders'));
    await tester.pumpAndSettle();
    expect(find.text('The club has no public Strava page.'), findsAtLeast(1));
    expect(find.text('Approve'), findsNothing);
    expect(find.text('Reject'), findsNothing);
  });

  testWidgets(
    'approving asks for confirmation and moves proposal without reload',
    (tester) async {
      var listGetCount = 0;
      mock.requestOverride = (method, path) {
        if (method == 'GET' && path == '/admin/organization-proposals') {
          listGetCount++;
        }
        return null;
      };

      await pumpScreen(tester);
      expect(listGetCount, 1);

      await tester.tap(find.text('Dorigny Cycling Club'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Approve'));
      await tester.pumpAndSettle();

      expect(find.text('Approve club'), findsOneWidget);
      expect(find.textContaining('service account'), findsOneWidget);
      TextButton confirmButton() => tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'Confirm approval'),
      );
      expect(confirmButton().onPressed, isNull);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Strava club ID'),
        '555',
      );
      await tester.pump();
      expect(confirmButton().onPressed, isNull, reason: 'sport required');

      await tester.tap(find.text('Cycle'));
      await tester.pump();
      expect(confirmButton().onPressed, isNotNull);

      await tester.tap(find.text('Confirm approval'));
      await tester.pumpAndSettle();

      expect(listGetCount, 1, reason: 'must not reload proposals list');
      expect(find.text('Approved Dorigny Cycling Club.'), findsOneWidget);
      expect(find.text('Dorigny Cycling Club'), findsNothing);

      await tester.tap(find.text('Approved'));
      await tester.pumpAndSettle();
      expect(find.text('Dorigny Cycling Club'), findsOneWidget);
    },
  );

  testWidgets(
    'rejecting requires at least 10 characters and moves proposal without reload',
    (tester) async {
      var listGetCount = 0;
      mock.requestOverride = (method, path) {
        if (method == 'GET' && path == '/admin/organization-proposals') {
          listGetCount++;
        }
        return null;
      };

      await pumpScreen(tester);
      expect(listGetCount, 1);

      await tester.tap(find.text('Lausanne Trail Runners'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Reject'));
      await tester.pumpAndSettle();

      TextButton confirmButton() => tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'Confirm rejection'),
      );
      expect(confirmButton().onPressed, isNull);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Rejection reason'),
        'Too short',
      );
      await tester.pump();
      expect(confirmButton().onPressed, isNull);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Rejection reason'),
        'Not an active campus club.',
      );
      await tester.pump();
      expect(confirmButton().onPressed, isNotNull);

      await tester.tap(find.text('Confirm rejection'));
      await tester.pumpAndSettle();

      expect(listGetCount, 1, reason: 'must not reload proposals list');
      expect(find.text('Rejected Lausanne Trail Runners.'), findsOneWidget);
      expect(find.text('Lausanne Trail Runners'), findsNothing);

      await tester.tap(find.text('Rejected'));
      await tester.pumpAndSettle();
      expect(find.text('Lausanne Trail Runners'), findsOneWidget);
      expect(find.text('Not an active campus club.'), findsOneWidget);
    },
  );

  testWidgets(
    'buttons show loading state, block dismiss and cannot be pressed twice',
    (tester) async {
      final completer = Completer<bool>();
      var approveCalls = 0;
      final proposal = OrganizationProposal(
        id: 9,
        clubName: 'Campus Swim Club',
        stravaUrl: 'https://www.strava.com/clubs/987654',
        description: 'Morning pool sessions.',
        contactName: 'Robin Doe',
        contactEmail: 'robin.doe@epfl.ch',
        isOrganizer: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => ProposalDetailSheet(
                    proposal: proposal,
                    onApprove: (_, _) {
                      approveCalls++;
                      return completer.future;
                    },
                    onReject: (_) async => true,
                  ),
                ),
                child: const Text('Open sheet'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open sheet'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Approve'));
      await tester.tap(find.text('Approve'));
      await tester.pumpAndSettle();

      // Numeric ID is prefilled from the URL, so selecting a sport enables confirm.
      expect(find.text('987654'), findsOneWidget);
      await tester.tap(find.text('Swim'));
      await tester.pump();

      await tester.tap(find.text('Confirm approval'));
      await tester.pump();

      expect(approveCalls, 1);
      final buttons = tester
          .widgetList<AppButton>(find.byType(AppButton))
          .toList();
      expect(buttons.first.isLoading, isTrue);
      expect(buttons.first.onPressed, isNull);
      expect(buttons.last.onPressed, isNull);

      final popScope = tester.widget<PopScope>(
        find.descendant(
          of: find.byType(ProposalDetailSheet),
          matching: find.byType(PopScope),
        ),
      );
      expect(popScope.canPop, isFalse);

      await Navigator.maybePop(
        tester.element(find.byType(ProposalDetailSheet)),
      );
      await tester.pump();
      expect(find.byType(ProposalDetailSheet), findsOneWidget);

      await tester.tap(find.byType(AppButton).first, warnIfMissed: false);
      await tester.pump();
      expect(approveCalls, 1);

      completer.complete(true);
      await tester.pumpAndSettle();
      expect(find.byType(ProposalDetailSheet), findsNothing);
    },
  );

  testWidgets(
    'keeps sheet open with preserved input on approve/reject errors and shows ErrorState on load error',
    (tester) async {
      mock.requestOverride = (method, path) {
        if (method == 'GET' && path == '/admin/organization-proposals') {
          return http.Response('error', 500);
        }
        return null;
      };

      await pumpScreen(tester);
      expect(
        find.text('Could not load club proposals. Please try again.'),
        findsOneWidget,
      );

      mock.requestOverride = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Dorigny Cycling Club'), findsOneWidget);

      // Duplicate Strava club ID '1001' returns 409 from MockOrganizationStore.
      await tester.tap(find.text('Dorigny Cycling Club'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Approve'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Strava club ID'),
        '1001',
      );
      await tester.tap(find.text('Cycle'));
      await tester.pump();
      await tester.tap(find.text('Confirm approval'));
      await tester.pumpAndSettle();

      expect(
        find.text('Another club already uses this Strava club id'),
        findsOneWidget,
      );
      expect(find.byType(ProposalDetailSheet), findsOneWidget);
      final buttonsAfterApproveError = tester
          .widgetList<AppButton>(find.byType(AppButton))
          .toList();
      expect(buttonsAfterApproveError.first.isLoading, isFalse);
      expect(buttonsAfterApproveError.first.onPressed, isNotNull);
      expect(buttonsAfterApproveError.last.onPressed, isNotNull);

      // Reopening the approve dialog preserves the entered club ID and sport.
      await tester.tap(find.text('Approve'));
      await tester.pumpAndSettle();
      expect(find.text('1001'), findsOneWidget);
      final approveConfirm = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'Confirm approval'),
      );
      expect(approveConfirm.onPressed, isNotNull);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      mock.requestOverride = (method, path) {
        if (method == 'POST' && path.endsWith('/reject')) {
          return http.Response('error', 500);
        }
        return null;
      };
      await tester.tap(find.text('Reject'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Rejection reason'),
        'Cannot verify this club right now.',
      );
      await tester.pump();
      await tester.tap(find.text('Confirm rejection'));
      await tester.pumpAndSettle();

      expect(
        find.text('Could not reject proposal. Please try again.'),
        findsOneWidget,
      );
      expect(find.byType(ProposalDetailSheet), findsOneWidget);
      final buttonsAfterRejectError = tester
          .widgetList<AppButton>(find.byType(AppButton))
          .toList();
      expect(buttonsAfterRejectError.last.isLoading, isFalse);
      expect(buttonsAfterRejectError.last.onPressed, isNotNull);

      // Reopening the reject dialog preserves the typed reason.
      await tester.tap(find.text('Reject'));
      await tester.pumpAndSettle();
      expect(find.text('Cannot verify this club right now.'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
    },
  );
}
