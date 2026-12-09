import 'dart:convert';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:http/http.dart' as http;
import 'api_service.dart';
import 'error_messages.dart';
import '../models/event.dart';
import '../models/organization.dart';
import '../models/organization_proposal.dart';

/// Partner organizations (Strava clubs) for users: directory, pages, follow
/// and proposals. Contract: docs/api/organizations.md.
class OrganizationService {
  static final OrganizationService _instance = OrganizationService._internal();
  factory OrganizationService() => _instance;
  OrganizationService._internal();

  final ApiService _apiService = ApiService();

  Future<List<Organization>> getOrganizations({
    String? query,
    int? limit,
    int? offset,
  }) async {
    final params = <String, String>{
      if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
      if (limit != null) 'limit': '$limit',
      if (offset != null) 'offset': '$offset',
    };
    final path = Uri(
      path: '/organizations',
      queryParameters: params.isEmpty ? null : params,
    );
    return _list(await _apiService.get('$path'), Organization.fromJson);
  }

  Future<Organization> getOrganization(int id) async {
    final response = await _apiService.get('/organizations/$id');
    _check(response, 'load the organization');
    return Organization.fromJson(json.decode(response.body));
  }

  Future<List<Event>> getOrganizationEvents(int id, {String? after}) async {
    final path = Uri(
      path: '/organizations/$id/events',
      queryParameters: after == null ? null : {'after': after},
    );
    return _list(await _apiService.get('$path'), Event.fromJson);
  }

  /// Follows [id] and returns its new follower count. Already following
  /// counts as success.
  Future<int?> follow(int id) async {
    final response = await _apiService.post(
      '/organizations/$id/followers',
      null,
    );
    if (response.statusCode == 409) return null;
    _check(response, 'follow the organization');
    return json.decode(response.body)['follower_count'] as int?;
  }

  /// Unfollows [id] and returns its new follower count. Not following
  /// (404) counts as success.
  Future<int?> unfollow(int id) async {
    final response = await _apiService.delete('/organizations/$id/followers');
    if (response.statusCode == 404) return null;
    _check(response, 'unfollow the organization');
    return json.decode(response.body)['follower_count'] as int?;
  }

  /// The organizations the user follows, paused ones included (check
  /// [Organization.status] before showing them).
  Future<List<Organization>> getFollowedOrganizations() async => _list(
    await _apiService.get('/users/me/organizations'),
    Organization.fromJson,
  );

  /// The proposals the user submitted, for the data export.
  Future<List<OrganizationProposal>> getMyProposals() async => _list(
    await _apiService.get('/users/me/organization-proposals'),
    OrganizationProposal.fromJson,
  );

  Future<OrganizationProposal> submitProposal(
    OrganizationProposal proposal,
  ) async {
    final response = await _apiService.post(
      '/organization-proposals',
      proposal.toRequestJson(),
    );
    _check(response, 'send the proposal');
    return OrganizationProposal.fromJson(json.decode(response.body));
  }

  List<T> _list<T>(
    http.Response response,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    if (response.statusCode == 404) return [];
    _check(response, 'load the list');
    final list = json.decode(response.body)['data'] as List? ?? [];
    return list.cast<Map<String, dynamic>>().map(fromJson).toList();
  }

  /// Throws a [UserFacingException] with the server's message on a 4xx, or a
  /// generic [Exception] otherwise.
  static void _check(http.Response response, String action) {
    if (response.statusCode >= 200 && response.statusCode < 300) return;
    final message = extractServerErrorMessage(response);
    if (message != null) throw UserFacingException(message);
    debugPrint('[OrganizationService] $action failed (${response.statusCode})');
    throw Exception('Could not $action');
  }
}
