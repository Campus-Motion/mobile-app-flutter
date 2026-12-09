import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/organization.dart';
import 'package:mobile_app/models/organization_proposal.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/error_messages.dart';
import 'package:mobile_app/services/event_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';
import 'package:mobile_app/services/organization_service.dart';

void main() {
  final mock = MockDataService();
  final service = OrganizationService();

  setUp(() {
    ApiService.mockMode = true;
    mock
      ..mockRole = 'student'
      ..setMockUserProfile(userId: 1)
      ..resetMockOrganizations();
  });

  tearDown(() {
    ApiService.mockMode = false;
    mock
      ..mockRole = 'student'
      ..resetMockOrganizations();
  });

  OrganizationProposal proposal({
    String url = 'https://www.strava.com/clubs/new-club',
    bool isOrganizer = true,
  }) => OrganizationProposal(
    clubName: 'New Club',
    stravaUrl: url,
    contactName: 'Alex Martin',
    contactEmail: 'alex.martin@epfl.ch',
    isOrganizer: isOrganizer,
  );

  group('OrganizationService', () {
    test('lists active organizations only, filtered by name', () async {
      final all = await service.getOrganizations();
      expect(all.map((o) => o.id), [1, 2]);
      expect(all.first.isFollowed, isTrue);

      final cycling = await service.getOrganizations(query: 'CYCL');
      expect(cycling.map((o) => o.name), ['Campus Road Cycling']);
    });

    test('a paused organization cannot be opened', () async {
      expect(service.getOrganization(3), throwsA(isA<UserFacingException>()));
    });

    test('follow and unfollow update the count and the list', () async {
      expect(await service.follow(2), 28);
      expect((await service.getFollowedOrganizations()).map((o) => o.id), [
        1,
        2,
      ]);
      expect(await service.follow(2), isNull, reason: '409 is a success');
      expect(await service.unfollow(2), 27);
      expect(await service.unfollow(2), isNull, reason: '404 is a success');
    });

    test('a paused organization can still be unfollowed', () async {
      mock.mockRole = 'admin';
      mock.handlePut('/admin/organizations/1', {'status': 'paused'});
      final followed = await service.getFollowedOrganizations();
      expect(followed.single.status, OrganizationStatus.paused);
      expect(await service.unfollow(1), 41);
    });

    test('a proposal link must be a Strava club page', () {
      final res = mock.handlePost('/organization-proposals', {
        'club_name': 'Club',
        'strava_url': 'https://example.com/clubs/1',
        'contact_name': 'A',
        'contact_email': 'a@epfl.ch',
        'is_organizer': true,
      });
      expect(res.statusCode, 400);
    });

    test('a non-text proposal field is a 400, not a crash', () {
      final res = mock.handlePost('/organization-proposals', {
        'club_name': 42,
        'strava_url': 'https://www.strava.com/clubs/x',
        'contact_name': 'A',
        'contact_email': 'a@epfl.ch',
        'is_organizer': true,
      });
      expect(res.statusCode, 400);
    });

    test('relayed events cannot be joined in the app', () {
      expect(mock.handlePost('/events/201/participants', null).statusCode, 409);
      expect(mock.handleDelete('/events/201/participants').statusCode, 409);
      expect(mock.handleGet('/events/201/participants').statusCode, 200);
    });

    test('returns visible upcoming events of an organization', () async {
      final events = await service.getOrganizationEvents(1);
      expect(events.map((e) => e.id), [201, 202]);
      expect(events.every((e) => e.organization?.id == 1), isTrue);
    });

    test(
      'submits a proposal and rejects duplicates and missing consent',
      () async {
        final sent = await service.submitProposal(proposal());
        expect(sent.id, greaterThan(0));
        expect(sent.status, ProposalStatus.pending);
        final mine = await service.getMyProposals();
        expect(mine.single.contactEmail, 'alex.martin@epfl.ch');
        mock.setMockUserProfile(userId: 2);
        expect(await service.getMyProposals(), isEmpty);
        mock.setMockUserProfile(userId: 1);

        expect(
          service.submitProposal(proposal()),
          throwsA(isA<UserFacingException>()),
        );
        expect(
          service.submitProposal(
            proposal(
              url: 'https://www.strava.com/clubs/other',
              isOrganizer: false,
            ),
          ),
          throwsA(isA<UserFacingException>()),
        );
      },
    );
  });

  group('EventService organization filters', () {
    test('/events hides hidden events and paused organizations', () async {
      final ids = (await EventService().getEvents()).map((e) => e.id);
      expect(ids, containsAll([101, 201, 202, 203, 204]));
      expect(ids, isNot(contains(205)));
      expect(ids, isNot(contains(206)));
    });

    test('filters by organization and by followed organizations', () async {
      final byOrganization = await EventService().getEvents(
        organizationIds: [2],
      );
      expect(byOrganization.map((e) => e.id), [203, 204]);

      final followed = await EventService().getEvents(followedOnly: true);
      expect(followed.map((e) => e.id), [202, 201]);
    });

    test(
      'paginates /events with pinned events first and exact slices',
      () async {
        final after = DateTime.now().toUtc().toIso8601String();
        final all = await EventService().getEvents(after: after);
        final page1 = await EventService().getEvents(
          limit: 3,
          offset: '0',
          after: after,
        );
        final page2 = await EventService().getEvents(
          limit: 3,
          offset: '3',
          after: after,
        );

        expect(page1.length, 3);
        expect(page1.first.id, 202);
        expect(page1.first.isPinned, isTrue);
        expect(page1.map((e) => e.id), all.take(3).map((e) => e.id));
        expect(page2, isNotEmpty);
        expect(page2.map((e) => e.id), all.skip(3).take(3).map((e) => e.id));
      },
    );
  });

  group('Admin endpoints', () {
    test('answer 403 to non-admins', () {
      for (final path in [
        '/admin/organization-proposals',
        '/admin/organizations',
        '/admin/events',
      ]) {
        expect(mock.handleGet(path).statusCode, 403, reason: path);
      }
      expect(
        mock
            .handlePost('/admin/organization-proposals/1/approve', null)
            .statusCode,
        403,
      );
    });

    test('approve needs the Strava club id and sports for the relay', () {
      mock.mockRole = 'admin';
      const path = '/admin/organization-proposals/1/approve';
      for (final body in <Map<String, dynamic>?>[
        null,
        {
          'sport_types': ['cycle'],
        },
        {
          'strava_club_id': 'dorigny-cc',
          'sport_types': ['cycle'],
        },
        {'strava_club_id': '555', 'sport_types': <String>[]},
        {
          'strava_club_id': '555',
          'sport_types': ['bike'],
        },
      ]) {
        expect(mock.handlePost(path, body).statusCode, 400, reason: '$body');
      }
      expect(
        mock.handlePost(path, {
          'strava_club_id': '1001',
          'sport_types': ['cycle'],
        }).statusCode,
        409,
        reason: 'club 1 already uses 1001',
      );

      final res = mock.handlePost(path, {
        'strava_club_id': '555',
        'sport_types': ['cycle'],
      });
      expect(res.statusCode, 200);
      final organization = json.decode(res.body);
      expect(organization['status'], 'active');
      expect(organization['strava_club_id'], '555');
      expect(organization['sport_types'], ['cycle']);
      expect(
        mock.handlePost(path, {
          'strava_club_id': '556',
          'sport_types': ['cycle'],
        }).statusCode,
        409,
        reason: 'already reviewed',
      );
    });

    test('an admin can correct the Strava club id', () {
      mock.mockRole = 'admin';
      const path = '/admin/organizations/2';
      expect(mock.handlePut(path, {'strava_club_id': '1001'}).statusCode, 409);
      expect(mock.handlePut(path, {'strava_club_id': 'x'}).statusCode, 400);
      final res = mock.handlePut(path, {'strava_club_id': '777'});
      expect(res.statusCode, 200);
      expect(json.decode(res.body)['strava_club_id'], '777');
      final unlinked = mock.handlePut(path, {'strava_club_id': null});
      expect(unlinked.statusCode, 200);
      expect(json.decode(unlinked.body)['strava_club_id'], isNull);
    });

    test('reject needs a reason', () {
      mock.mockRole = 'admin';
      const path = '/admin/organization-proposals/2/reject';
      expect(mock.handlePost(path, {'reason': 'short'}).statusCode, 400);
      expect(
        mock.handlePost(path, {'reason': 'Not a sports club.'}).statusCode,
        200,
      );
    });

    test('hiding an event removes it from /events', () async {
      mock.mockRole = 'admin';
      expect(
        mock.handlePut('/admin/events/201', {'is_hidden': true}).statusCode,
        200,
      );
      final ids = (await EventService().getEvents()).map((e) => e.id);
      expect(ids, isNot(contains(201)));
    });

    test('managers can be added once and removed', () {
      mock.mockRole = 'admin';
      const path = '/admin/organizations/2/managers';
      expect(mock.handlePost('$path/2', null).statusCode, 201);
      expect(mock.handlePost('$path/2', null).statusCode, 409);
      expect(mock.handlePost('$path/99', null).statusCode, 404);
      expect(mock.handleDelete('$path/2').statusCode, 200);
    });

    test('pausing an organization hides its events', () async {
      mock.mockRole = 'admin';
      expect(
        mock.handlePut('/admin/organizations/1', {
          'status': 'paused',
        }).statusCode,
        200,
      );
      final ids = (await EventService().getEvents()).map((e) => e.id);
      expect(ids, isNot(contains(201)));
      for (final body in [
        {'status': 'gone'},
        {'status': null},
        {'name': null},
        {'name': ' '},
      ]) {
        expect(
          mock.handlePut('/admin/organizations/2', body).statusCode,
          400,
          reason: '$body',
        );
      }
    });
  });
}
