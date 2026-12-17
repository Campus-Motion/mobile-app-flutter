import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/organization.dart';
import 'package:mobile_app/widgets/follow_button.dart';
import 'package:mobile_app/widgets/labeled_text_field.dart';
import 'package:mobile_app/widgets/organization_card.dart';
import 'package:mobile_app/widgets/search_field.dart';

void main() {
  Widget host(Widget child, {double width = 400}) => MaterialApp(
    home: Scaffold(
      body: Center(
        child: SizedBox(width: width, child: child),
      ),
    ),
  );

  const club = Organization(
    id: 1,
    name: 'Leman Triathlon Club',
    sportTypes: ['swim', 'cycle', 'run'],
    followerCount: 1,
  );

  group('FollowButton', () {
    testWidgets('shows the state and reports taps', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        host(FollowButton(isFollowing: false, onPressed: () => taps++)),
      );
      expect(find.text('Follow'), findsOneWidget);
      await tester.tap(find.text('Follow'));
      expect(taps, 1);

      await tester.pumpWidget(
        host(
          FollowButton(
            isFollowing: true,
            followingLabel: 'Unfollow',
            onPressed: () {},
          ),
        ),
      );
      expect(find.text('Unfollow'), findsOneWidget);
    });

    testWidgets('shows a spinner and ignores taps while pending', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        host(
          FollowButton(
            isFollowing: false,
            isPending: true,
            pendingSemanticsLabel: 'Following alice',
            onPressed: () => taps++,
          ),
        ),
      );
      expect(find.text('Follow'), findsNothing);
      expect(find.bySemanticsLabel('Following alice'), findsOneWidget);
      await tester.tap(find.byType(FollowButton));
      expect(taps, 0);
    });
  });

  group('OrganizationCard', () {
    testWidgets('shows initials, sports, followers and the badge', (
      tester,
    ) async {
      await tester.pumpWidget(host(const OrganizationCard(organization: club)));

      expect(find.text('Leman Triathlon Club'), findsOneWidget);
      expect(find.text('LT'), findsOneWidget);
      expect(find.text('Swim · Cycle · Run · 1 follower'), findsOneWidget);
      expect(find.text('via Strava'), findsOneWidget);
      expect(find.byType(FollowButton), findsNothing);
    });

    testWidgets('has a follow toggle and opens on tap', (tester) async {
      var opened = false;
      var toggled = false;
      await tester.pumpWidget(
        host(
          OrganizationCard(
            organization: club.copyWith(isFollowed: true),
            onTap: () => opened = true,
            onFollowToggle: () => toggled = true,
          ),
        ),
      );

      await tester.tap(find.text('Following'));
      expect(toggled, isTrue);
      await tester.tap(find.text('Leman Triathlon Club'));
      expect(opened, isTrue);
    });

    testWidgets('a long name does not overflow at 320 px', (tester) async {
      await tester.pumpWidget(
        host(
          OrganizationCard(
            organization: club.copyWith(followerCount: 12345),
            onFollowToggle: () {},
          ),
          width: 320,
        ),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders optional badge and footer slots', (tester) async {
      await tester.pumpWidget(
        host(
          const OrganizationCard(
            organization: club,
            badge: Text('Paused'),
            footer: Text('Admin actions'),
          ),
          width: 320,
        ),
      );
      expect(find.text('Paused'), findsOneWidget);
      expect(find.text('Admin actions'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('LabeledTextField', () {
    testWidgets('shows its label and validation message', (tester) async {
      final controller = TextEditingController();
      final formKey = GlobalKey<FormState>();
      await tester.pumpWidget(
        host(
          Form(
            key: formKey,
            child: LabeledTextField(
              label: 'Club name',
              controller: controller,
              maxLength: 10,
              validator: (v) => v!.isEmpty ? 'Club name is required' : null,
            ),
          ),
        ),
      );

      expect(find.text('Club name'), findsOneWidget);
      expect(find.text('0/10'), findsOneWidget);
      formKey.currentState!.validate();
      await tester.pump();
      expect(find.text('Club name is required'), findsOneWidget);
    });
  });

  group('SearchField', () {
    testWidgets('reports typed text', (tester) async {
      String? typed;
      await tester.pumpWidget(
        host(
          SearchField(
            controller: TextEditingController(),
            onChanged: (v) => typed = v,
            hintText: 'Search clubs',
          ),
        ),
      );
      expect(find.text('Search clubs'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'lake');
      expect(typed, 'lake');
    });
  });
}
