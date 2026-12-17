import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/organization_proposal.dart';
import 'package:mobile_app/widgets/proposal_card.dart';

void main() {
  OrganizationProposal makeProposal({
    String clubName = 'Dorigny Cycling Club',
    String description = 'Road rides from campus every Saturday.',
    String contactName = 'Alex Martin',
    ProposalStatus status = ProposalStatus.pending,
    String? rejectionReason,
  }) => OrganizationProposal(
    id: 1,
    clubName: clubName,
    stravaUrl: 'https://www.strava.com/clubs/dorigny-cc',
    description: description,
    contactName: contactName,
    contactEmail: 'alex.martin@epfl.ch',
    isOrganizer: true,
    status: status,
    rejectionReason: rejectionReason,
    submittedAt: DateTime(2026, 12, 1, 9, 30),
  );

  testWidgets('renders pending proposal details and handles tap', (
    tester,
  ) async {
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProposalCard(
            proposal: makeProposal(),
            onTap: () => tapped = true,
          ),
        ),
      ),
    );

    expect(find.text('Dorigny Cycling Club'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);
    expect(find.text('Alex Martin · Dec 1, 2026'), findsOneWidget);
    expect(find.text('Road rides from campus every Saturday.'), findsOneWidget);

    await tester.tap(find.byType(ProposalCard));
    expect(tapped, isTrue);
  });

  testWidgets('renders approved proposal without description', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProposalCard(
            proposal: makeProposal(
              description: '',
              status: ProposalStatus.approved,
            ),
          ),
        ),
      ),
    );

    expect(find.text('Approved'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
  });

  testWidgets('renders rejected proposal with rejection reason preview', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProposalCard(
            proposal: makeProposal(
              status: ProposalStatus.rejected,
              rejectionReason: 'The club has no public Strava page.',
            ),
          ),
        ),
      ),
    );

    expect(find.text('Rejected'), findsOneWidget);
    expect(find.text('The club has no public Strava page.'), findsOneWidget);
    expect(find.text('Road rides from campus every Saturday.'), findsNothing);
  });

  testWidgets('does not overflow on a 320 px screen with long text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProposalCard(
            proposal: makeProposal(
              clubName: 'EPFL and UNIL Ultra Endurance Alpine Running Club',
              contactName: 'Alexandrine-Marie von der Weid-Lausanne',
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
  });
}
