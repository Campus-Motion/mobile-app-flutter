import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:mobile_app/models/event.dart';
import 'package:mobile_app/models/organization.dart';
import 'package:mobile_app/models/organization_proposal.dart';
import 'package:mobile_app/models/user.dart';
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
    checkResponse(response, 'load club proposals', 'AdminService');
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
    checkResponse(response, 'approve the proposal', 'AdminService');
    return Organization.fromJson(json.decode(response.body));
  }

  /// Rejects proposal [id] with a [reason] of at least
  /// [minRejectionReasonLength] characters.
  Future<OrganizationProposal> rejectProposal(int id, String reason) async {
    final response = await _apiService.post(
      '/admin/organization-proposals/$id/reject',
      {'reason': reason.trim()},
    );
    checkResponse(response, 'reject the proposal', 'AdminService');
    return OrganizationProposal.fromJson(json.decode(response.body));
  }

  /// Lists all organizations regardless of status, optionally filtered by
  /// [status].
  Future<List<Organization>> getOrganizations({
    OrganizationStatus? status,
  }) async {
    final path = Uri(
      path: '/admin/organizations',
      queryParameters: status == null ? null : {'status': status.name},
    );
    final response = await _apiService.get('$path');
    checkResponse(response, 'load partner clubs', 'AdminService');
    final list = json.decode(response.body)['data'] as List? ?? [];
    return list
        .cast<Map<String, dynamic>>()
        .map(Organization.fromJson)
        .toList();
  }

  /// Loads a single organization by [id] from the admin list (including paused
  /// organizations that `/organizations/{id}` hides).
  Future<Organization> getOrganization(int id) async {
    final organizations = await getOrganizations();
    for (final organization in organizations) {
      if (organization.id == id) return organization;
    }
    throw const UserFacingException('Organization not found');
  }

  /// Updates the provided fields of organization [id].
  ///
  /// Set [clearLogoUrl] to `true` to clear `logo_url` (`null`), and
  /// [unlinkStrava] to `true` to clear `strava_club_id` (`null`) so the email
  /// relay ignores the club.
  Future<Organization> updateOrganization(
    int id, {
    String? name,
    String? description,
    String? logoUrl,
    bool clearLogoUrl = false,
    String? stravaClubId,
    bool unlinkStrava = false,
    List<String>? sportTypes,
    OrganizationStatus? status,
  }) async {
    final body = <String, dynamic>{
      if (name != null) 'name': name.trim(),
      if (description != null) 'description': description.trim(),
      if (clearLogoUrl)
        'logo_url': null
      else if (logoUrl != null)
        'logo_url': logoUrl.trim(),
      if (unlinkStrava)
        'strava_club_id': null
      else if (stravaClubId != null)
        'strava_club_id': stravaClubId.trim(),
      'sport_types': ?sportTypes,
      if (status != null) 'status': status.name,
    };
    final response = await _apiService.put('/admin/organizations/$id', body);
    checkResponse(response, 'update the organization', 'AdminService');
    return Organization.fromJson(
      json.decode(response.body) as Map<String, dynamic>,
    );
  }

  /// Lists the community managers of organization [organizationId].
  Future<List<User>> getManagers(int organizationId) async {
    final response = await _apiService.get(
      '/admin/organizations/$organizationId/managers',
    );
    checkResponse(response, 'load community managers', 'AdminService');
    return _users(response);
  }

  /// Makes user [userId] a community manager of organization
  /// [organizationId] and returns the updated managers. The backend answers
  /// 409 when they already are one.
  Future<List<User>> addManager(int organizationId, int userId) async {
    final response = await _apiService.post(
      '/admin/organizations/$organizationId/managers/$userId',
      null,
    );
    checkResponse(response, 'add the community manager', 'AdminService');
    return _users(response);
  }

  /// Removes user [userId] from the community managers of organization
  /// [organizationId] and returns the updated managers.
  Future<List<User>> removeManager(int organizationId, int userId) async {
    final response = await _apiService.delete(
      '/admin/organizations/$organizationId/managers/$userId',
    );
    checkResponse(response, 'remove the community manager', 'AdminService');
    return _users(response);
  }

  List<User> _users(http.Response response) {
    final list = json.decode(response.body)['data'] as List? ?? [];
    return list.cast<Map<String, dynamic>>().map(User.fromJson).toList();
  }

  /// Lists events starting after [after], hidden ones included, optionally
  /// filtered by [organizationId] and [source].
  Future<List<Event>> getEvents({
    required DateTime after,
    int? organizationId,
    EventSource? source,
  }) async {
    final path = Uri(
      path: '/admin/events',
      queryParameters: {
        'after': after.toUtc().toIso8601String(),
        'organization_id': ?organizationId?.toString(),
        if (source != null)
          'source': source == EventSource.strava ? 'strava' : 'campus_motion',
      },
    );
    final response = await _apiService.get('$path');
    checkResponse(response, 'load events', 'AdminService');
    final list = json.decode(response.body)['data'] as List? ?? [];
    return list.cast<Map<String, dynamic>>().map(Event.fromJson).toList();
  }

  /// Hides or shows and pins or unpins event [id]; returns the updated event.
  Future<Event> updateEvent(int id, {bool? isHidden, bool? isPinned}) async {
    final response = await _apiService.put('/admin/events/$id', {
      'is_hidden': ?isHidden,
      'is_pinned': ?isPinned,
    });
    checkResponse(response, 'update the event', 'AdminService');
    return Event.fromJson(json.decode(response.body) as Map<String, dynamic>);
  }
}
