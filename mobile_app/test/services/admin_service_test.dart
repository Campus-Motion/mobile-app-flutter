import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_app/models/organization.dart';
import 'package:mobile_app/models/organization_proposal.dart';
import 'package:mobile_app/services/admin_service.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/error_messages.dart';
import 'package:mobile_app/services/mock_data_service.dart';

void main() {
  final mock = MockDataService();
  final service = AdminService();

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

  group('AdminService', () {
    test('lists proposals newest first and filters by status', () async {
      final all = await service.getProposals();
      expect(all.map((p) => p.id), [1, 2, 3]);

      final pending = await service.getProposals(
        status: ProposalStatus.pending,
      );
      expect(pending.map((p) => p.id), [1, 2]);

      final rejected = await service.getProposals(
        status: ProposalStatus.rejected,
      );
      expect(rejected.map((p) => p.id), [3]);

      final approved = await service.getProposals(
        status: ProposalStatus.approved,
      );
      expect(approved, isEmpty);
    });

    test('approves a pending proposal and creates an active club', () async {
      final organization = await service.approveProposal(
        1,
        stravaClubId: ' 555 ',
        sportTypes: const ['cycle'],
      );

      expect(organization.name, 'Dorigny Cycling Club');
      expect(organization.status, OrganizationStatus.active);
      expect(organization.stravaClubId, '555');
      expect(organization.sportTypes, ['cycle']);

      final approved = await service.getProposals(
        status: ProposalStatus.approved,
      );
      expect(approved.map((p) => p.id), [1]);

      expect(
        service.approveProposal(
          1,
          stravaClubId: '556',
          sportTypes: const ['cycle'],
        ),
        throwsA(isA<UserFacingException>()),
      );
    });

    test('rejects invalid approval inputs with UserFacingException', () async {
      expect(
        service.approveProposal(
          1,
          stravaClubId: 'not-a-number',
          sportTypes: const ['cycle'],
        ),
        throwsA(isA<UserFacingException>()),
      );
      expect(
        service.approveProposal(1, stravaClubId: '1001', sportTypes: ['cycle']),
        throwsA(isA<UserFacingException>()),
      );
    });

    test('rejects a pending proposal with a reason', () async {
      expect(
        service.rejectProposal(2, 'too short'),
        throwsA(isA<UserFacingException>()),
      );

      final updated = await service.rejectProposal(
        2,
        '  Not an active campus club.  ',
      );
      expect(updated.id, 2);
      expect(updated.status, ProposalStatus.rejected);
      expect(updated.rejectionReason, 'Not an active campus club.');

      final rejected = await service.getProposals(
        status: ProposalStatus.rejected,
      );
      expect(rejected.map((p) => p.id), contains(2));
    });

    test('rejects non-admin callers with Forbidden', () async {
      mock.mockRole = 'student';
      expect(service.getProposals(), throwsA(isA<UserFacingException>()));
      expect(
        service.approveProposal(
          1,
          stravaClubId: '555',
          sportTypes: const ['cycle'],
        ),
        throwsA(isA<UserFacingException>()),
      );
      expect(
        service.rejectProposal(1, 'Missing required club details.'),
        throwsA(isA<UserFacingException>()),
      );
    });

    test('throws a generic Exception on 5xx responses', () async {
      mock.requestOverride = (_, _) => http.Response('error', 500);
      expect(service.getProposals(), throwsA(isA<Exception>()));
    });
  });
}
