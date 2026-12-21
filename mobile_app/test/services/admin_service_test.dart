import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_app/models/event.dart';
import 'package:mobile_app/models/organization.dart';
import 'package:mobile_app/models/organization_proposal.dart';
import 'package:mobile_app/services/admin_service.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/error_messages.dart';
import 'package:mobile_app/services/event_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';
import 'package:mobile_app/services/organization_service.dart';

void main() {
  final mock = MockDataService();
  final admin = AdminService();

  setUp(() {
    ApiService.mockMode = true;
    mock
      ..requestOverride = null
      ..mockRole = 'admin'
      ..setMockUserProfile(userId: 1)
      ..resetMockOrganizations();
  });

  tearDown(() {
    ApiService.mockMode = false;
    mock
      ..requestOverride = null
      ..mockRole = 'student'
      ..resetMockOrganizations();
  });

  group('AdminService proposals', () {
    test('lists proposals newest first and filters by status', () async {
      final all = await admin.getProposals();
      expect(all.map((p) => p.id), [1, 2, 3]);

      final pending = await admin.getProposals(status: ProposalStatus.pending);
      expect(pending.map((p) => p.id), [1, 2]);

      final rejected = await admin.getProposals(
        status: ProposalStatus.rejected,
      );
      expect(rejected.map((p) => p.id), [3]);

      final approved = await admin.getProposals(
        status: ProposalStatus.approved,
      );
      expect(approved, isEmpty);
    });

    test('approves a pending proposal and creates an active club', () async {
      final organization = await admin.approveProposal(
        1,
        stravaClubId: ' 555 ',
        sportTypes: const ['cycle'],
      );

      expect(organization.name, 'Dorigny Cycling Club');
      expect(organization.status, OrganizationStatus.active);
      expect(organization.stravaClubId, '555');
      expect(organization.sportTypes, ['cycle']);

      final approved = await admin.getProposals(
        status: ProposalStatus.approved,
      );
      expect(approved.map((p) => p.id), [1]);

      expect(
        admin.approveProposal(
          1,
          stravaClubId: '556',
          sportTypes: const ['cycle'],
        ),
        throwsA(isA<UserFacingException>()),
      );
    });

    test('rejects invalid approval inputs with UserFacingException', () async {
      expect(
        admin.approveProposal(
          1,
          stravaClubId: 'not-a-number',
          sportTypes: const ['cycle'],
        ),
        throwsA(isA<UserFacingException>()),
      );
      expect(
        admin.approveProposal(1, stravaClubId: '1001', sportTypes: ['cycle']),
        throwsA(isA<UserFacingException>()),
      );
    });

    test('rejects a pending proposal with a reason', () async {
      expect(
        admin.rejectProposal(2, 'too short'),
        throwsA(isA<UserFacingException>()),
      );

      final updated = await admin.rejectProposal(
        2,
        '  Not an active campus club.  ',
      );
      expect(updated.id, 2);
      expect(updated.status, ProposalStatus.rejected);
      expect(updated.rejectionReason, 'Not an active campus club.');

      final rejected = await admin.getProposals(
        status: ProposalStatus.rejected,
      );
      expect(rejected.map((p) => p.id), contains(2));
    });

    test('rejects non-admin callers with Forbidden', () async {
      mock.mockRole = 'student';
      expect(admin.getProposals(), throwsA(isA<UserFacingException>()));
      expect(
        admin.approveProposal(
          1,
          stravaClubId: '555',
          sportTypes: const ['cycle'],
        ),
        throwsA(isA<UserFacingException>()),
      );
      expect(
        admin.rejectProposal(1, 'Missing required club details.'),
        throwsA(isA<UserFacingException>()),
      );
    });

    test('throws a generic Exception on 5xx responses', () async {
      mock.requestOverride = (_, _) => http.Response('error', 500);
      expect(admin.getProposals(), throwsA(isA<Exception>()));
    });
  });

  group('AdminService organizations', () {
    test('lists all organizations and filters by status', () async {
      final all = await admin.getOrganizations();
      expect(all.map((o) => o.id), [1, 2, 3]);

      final active = await admin.getOrganizations(
        status: OrganizationStatus.active,
      );
      expect(active.map((o) => o.id), [1, 2]);

      final paused = await admin.getOrganizations(
        status: OrganizationStatus.paused,
      );
      expect(paused.map((o) => o.id), [3]);
    });

    test(
      'getOrganization loads active and paused clubs and rejects unknown',
      () async {
        final paused = await admin.getOrganization(3);
        expect(paused.name, 'Leman Triathlon Club');
        expect(paused.status, OrganizationStatus.paused);

        expect(admin.getOrganization(999), throwsA(isA<UserFacingException>()));
      },
    );

    test(
      'updates metadata, logo URL, Strava club ID and sport types',
      () async {
        final updated = await admin.updateOrganization(
          1,
          name: '  Lakeside Track Club  ',
          description: '  Track and lake runs.  ',
          logoUrl: 'https://campusmotion.ch/logos/lakeside.png',
          stravaClubId: '98765',
          sportTypes: ['run', 'walk'],
        );
        expect(updated.name, 'Lakeside Track Club');
        expect(updated.description, 'Track and lake runs.');
        expect(updated.logoUrl, 'https://campusmotion.ch/logos/lakeside.png');
        expect(updated.stravaClubId, '98765');
        expect(updated.sportTypes, ['run', 'walk']);

        final cleared = await admin.updateOrganization(
          1,
          clearLogoUrl: true,
          unlinkStrava: true,
        );
        expect(cleared.logoUrl, isNull);
        expect(cleared.stravaClubId, isNull);
      },
    );

    test(
      'pausing and resuming updates directory and feed visibility',
      () async {
        final paused = await admin.updateOrganization(
          1,
          status: OrganizationStatus.paused,
        );
        expect(paused.status, OrganizationStatus.paused);

        final directoryIds = (await OrganizationService().getOrganizations())
            .map((o) => o.id);
        expect(directoryIds, isNot(contains(1)));

        final feedIds = (await EventService().getEvents()).map((e) => e.id);
        expect(feedIds, isNot(contains(201)));
        expect(feedIds, isNot(contains(202)));

        final resumed = await admin.updateOrganization(
          1,
          status: OrganizationStatus.active,
        );
        expect(resumed.status, OrganizationStatus.active);

        final restoredDir = (await OrganizationService().getOrganizations())
            .map((o) => o.id);
        expect(restoredDir, contains(1));

        final restoredFeed = (await EventService().getEvents()).map(
          (e) => e.id,
        );
        expect(restoredFeed, containsAll([201, 202]));
      },
    );

    test(
      'surfaces 4xx server messages on invalid updates and non-admin',
      () async {
        expect(
          admin.updateOrganization(2, stravaClubId: '1001'),
          throwsA(
            isA<UserFacingException>().having(
              (e) => e.message,
              'message',
              contains('Strava club id'),
            ),
          ),
        );
        expect(
          admin.updateOrganization(2, name: '   '),
          throwsA(isA<UserFacingException>()),
        );
        expect(
          admin.updateOrganization(2, sportTypes: const []),
          throwsA(isA<UserFacingException>()),
        );

        mock.mockRole = 'student';
        expect(
          admin.getOrganizations(),
          throwsA(
            isA<UserFacingException>().having(
              (e) => e.message,
              'message',
              'Forbidden',
            ),
          ),
        );
        expect(
          admin.updateOrganization(1, status: OrganizationStatus.paused),
          throwsA(isA<UserFacingException>()),
        );
      },
    );
  });

  group('AdminService community managers', () {
    test('lists, adds once and removes managers', () async {
      expect((await admin.getManagers(1)).map((u) => u.username), ['Marc.V']);

      final added = await admin.addManager(1, 2);
      expect(added.map((u) => u.id), [3, 2]);
      expect(
        admin.addManager(1, 2),
        throwsA(
          isA<UserFacingException>().having(
            (e) => e.message,
            'message',
            'Already a manager',
          ),
        ),
      );

      final removed = await admin.removeManager(1, 3);
      expect(removed.map((u) => u.id), [2]);
      expect(admin.removeManager(1, 3), throwsA(isA<UserFacingException>()));
    });
  });

  group('AdminService events', () {
    test('lists upcoming events by start time, hidden ones included', () async {
      final events = await admin.getEvents(after: DateTime.now());
      expect(events.map((e) => e.id), [201, 203, 205, 206, 202, 204]);
      expect(events.firstWhere((e) => e.id == 206).isHidden, isTrue);
      expect(events.firstWhere((e) => e.id == 202).isPinned, isTrue);

      final club2 = await admin.getEvents(
        after: DateTime.now(),
        organizationId: 2,
        source: EventSource.strava,
      );
      expect(club2.map((e) => e.id), [203, 204]);
      expect(
        await admin.getEvents(
          after: DateTime.now(),
          source: EventSource.campusMotion,
        ),
        isEmpty,
      );
    });

    test('hides and pins an event; hidden events leave the feed', () async {
      final hidden = await admin.updateEvent(201, isHidden: true);
      expect(hidden.isHidden, isTrue);
      expect(
        (await EventService().getEvents()).map((e) => e.id),
        isNot(contains(201)),
      );

      final pinned = await admin.updateEvent(203, isPinned: true);
      expect(pinned.isPinned, isTrue);
      expect(pinned.isHidden, isFalse);

      expect(admin.updateEvent(999, isPinned: true), throwsA(isA<Exception>()));
    });
  });
}
