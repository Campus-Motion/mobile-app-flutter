import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/organization.dart';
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
      ..mockRole = 'admin'
      ..setMockUserProfile(userId: 1)
      ..resetMockOrganizations();
  });

  tearDown(() {
    ApiService.mockMode = false;
    mock
      ..mockRole = 'student'
      ..resetMockOrganizations();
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
}
