import 'dart:convert';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:http/http.dart' as http;
import 'package:mobile_app/models/organization.dart';
import 'package:mobile_app/models/organization_proposal.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/error_messages.dart';

/// Admin endpoints for partner organizations and moderation.
/// Contract: docs/api/organizations.md.
class AdminService {
  static final AdminService _instance = AdminService._internal();
  factory AdminService() => _instance;
  AdminService._internal();

  static const int minRejectionReasonLength = 10;

  final ApiService _apiService = ApiService();

  /// Lists club proposals, newest first, optionally filtered by [status].
  Future<List<OrganizationProposal>> getProposals({
    ProposalStatus? status,
  }) async {
    final path = Uri(
      path: '/admin/organization-proposals',
      queryParameters: status == null ? null : {'status': status.name},
    );
    final response = await _apiService.get('$path');
    _check(response, 'load club proposals');
    final list = json.decode(response.body)['data'] as List? ?? [];
    return list
        .cast<Map<String, dynamic>>()
        .map(OrganizationProposal.fromJson)
        .toList();
  }

  /// Approves proposal [id] and creates an active [Organization] linked to
  /// [stravaClubId] with [sportTypes].
  Future<Organization> approveProposal(
    int id, {
    required String stravaClubId,
    required List<String> sportTypes,
  }) async {
    final response = await _apiService.post(
      '/admin/organization-proposals/$id/approve',
      {'strava_club_id': stravaClubId.trim(), 'sport_types': sportTypes},
    );
    _check(response, 'approve the proposal');
    return Organization.fromJson(json.decode(response.body));
  }

  /// Rejects proposal [id] with a [reason] of at least
  /// [minRejectionReasonLength] characters.
  Future<OrganizationProposal> rejectProposal(int id, String reason) async {
    final response = await _apiService.post(
      '/admin/organization-proposals/$id/reject',
      {'reason': reason.trim()},
    );
    _check(response, 'reject the proposal');
    return OrganizationProposal.fromJson(json.decode(response.body));
  }

  static void _check(http.Response response, String action) {
    if (response.statusCode >= 200 && response.statusCode < 300) return;
    final message = extractServerErrorMessage(response);
    if (message != null) throw UserFacingException(message);
    debugPrint('[AdminService] $action failed (${response.statusCode})');
    throw Exception('Could not $action');
  }
}
