import 'dart:convert';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:http/http.dart' as http;
import 'package:mobile_app/models/organization.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/error_messages.dart';

/// Admin endpoints for managing partner organizations.
/// Contract: docs/api/organizations.md.
class AdminService {
  static final AdminService _instance = AdminService._internal();
  factory AdminService() => _instance;
  AdminService._internal();

  final ApiService _apiService = ApiService();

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
    _check(response, 'load partner clubs');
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
    _check(response, 'update the organization');
    return Organization.fromJson(
      json.decode(response.body) as Map<String, dynamic>,
    );
  }

  /// Throws a [UserFacingException] with the server's message on a 4xx, or a
  /// generic [Exception] otherwise.
  static void _check(http.Response response, String action) {
    if (response.statusCode >= 200 && response.statusCode < 300) return;
    final message = extractServerErrorMessage(response);
    if (message != null) throw UserFacingException(message);
    debugPrint('[AdminService] $action failed (${response.statusCode})');
    throw Exception('Could not $action');
  }
}
