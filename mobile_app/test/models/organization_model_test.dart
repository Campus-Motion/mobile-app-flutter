import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/event.dart';
import 'package:mobile_app/models/organization.dart';
import 'package:mobile_app/models/organization_proposal.dart';
import 'package:mobile_app/models/user.dart';

void main() {
  group('Organization', () {
    test('parses the API payload', () {
      final organization = Organization.fromJson({
        'id': 1,
        'name': 'Lakeside Runners',
        'description': 'Weekly runs.',
        'strava_club_id': 1234567,
        'strava_url': 'https://www.strava.com/clubs/1234567',
        'sport_types': ['run'],
        'city': 'Lausanne',
        'follower_count': 42,
        'is_followed': true,
        'status': 'paused',
      });

      expect(organization.name, 'Lakeside Runners');
      expect(organization.stravaClubId, '1234567');
      expect(organization.sportTypes, ['run']);
      expect(organization.followerCount, 42);
      expect(organization.isFollowed, isTrue);
      expect(organization.status, OrganizationStatus.paused);
      expect(organization.toJson(), {
        'id': 1,
        'name': 'Lakeside Runners',
        'description': 'Weekly runs.',
        'logo_url': null,
        'strava_club_id': '1234567',
        'strava_url': 'https://www.strava.com/clubs/1234567',
        'sport_types': ['run'],
        'city': 'Lausanne',
        'follower_count': 42,
        'is_followed': true,
        'status': 'paused',
      });
    });

    test('defaults missing and unknown fields', () {
      final organization = Organization.fromJson({
        'id': 2,
        'name': 'Club',
        'status': 'archived',
      });

      expect(organization.sportTypes, isEmpty);
      expect(organization.followerCount, 0);
      expect(organization.isFollowed, isFalse);
      expect(organization.status, OrganizationStatus.active);
    });
  });

  group('OrganizationProposal', () {
    test('sends only the fields the form fills in', () {
      final proposal = OrganizationProposal(
        clubName: 'Dorigny Cycling Club',
        stravaUrl: 'https://www.strava.com/clubs/dorigny-cc',
        contactName: 'Alex Martin',
        contactEmail: 'alex.martin@epfl.ch',
        isOrganizer: true,
      );

      expect(proposal.toRequestJson(), {
        'club_name': 'Dorigny Cycling Club',
        'strava_url': 'https://www.strava.com/clubs/dorigny-cc',
        'description': '',
        'contact_name': 'Alex Martin',
        'contact_email': 'alex.martin@epfl.ch',
        'is_organizer': true,
      });
    });

    test('parses a reviewed proposal', () {
      final proposal = OrganizationProposal.fromJson({
        'id': 3,
        'club_name': 'Night Riders',
        'status': 'rejected',
        'rejection_reason': 'No public Strava page.',
        'submitted_at': '2026-12-01T09:30:00Z',
      });

      expect(proposal.status, ProposalStatus.rejected);
      expect(proposal.rejectionReason, 'No public Strava page.');
      expect(proposal.submittedAt.toUtc(), DateTime.utc(2026, 12, 1, 9, 30));
      expect(proposal.toJson(), containsPair('status', 'rejected'));
      expect(
        proposal.toJson(),
        containsPair('submitted_at', '2026-12-01T09:30:00.000Z'),
      );

      final updated = proposal.copyWith(status: ProposalStatus.approved);
      expect(updated.status, ProposalStatus.approved);
      expect(updated.clubName, 'Night Riders');
      expect(updated.rejectionReason, 'No public Strava page.');
    });
  });

  group('Event organization fields', () {
    test('parses a relayed Strava event', () {
      final event = Event.fromJson({
        'id': 201,
        'title': 'Thursday Lake Run',
        'start_time': '2026-12-10T17:00:00Z',
        'source': 'strava',
        'strava_url': 'https://www.strava.com/clubs/1001/group_events/201',
        'organization': {'id': 1, 'name': 'Lakeside Runners'},
        'location': 'Dorigny',
        'is_pinned': true,
      });

      expect(event.source, EventSource.strava);
      expect(event.organization?.name, 'Lakeside Runners');
      expect(event.externalUrl, contains('strava.com'));
      expect(event.location, 'Dorigny');
      expect(event.isPinned, isTrue);
    });

    test('an older payload is a Campus Motion event', () {
      final event = Event.fromJson({
        'id': 101,
        'title': 'Sunset Lake Trail Run',
        'start_time': '2026-12-10T17:00:00Z',
      });

      expect(event.source, EventSource.campusMotion);
      expect(event.organization, isNull);
      expect(event.externalUrl, isNull);
      expect(event.isPinned, isFalse);
    });
  });

  test('User.isAdmin is true only for the admin role', () {
    User user(String role) =>
        User.fromJson({'id': 1, 'username': 'a', 'role': role});
    expect(user('admin').isAdmin, isTrue);
    expect(user('moderator').isAdmin, isFalse);
    expect(user('user').isAdmin, isFalse);
  });
}
