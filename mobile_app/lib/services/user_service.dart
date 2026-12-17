import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:mobile_app/services/activity_draft_service.dart';
import 'api_service.dart';
import 'error_messages.dart';
import 'health_key_service.dart';
import '../models/user.dart';
import '../models/user_preferences.dart';
import '../models/health.dart';

class UserNotFoundException implements Exception {
  const UserNotFoundException();

  @override
  String toString() => 'User not found';
}

class UserPage {
  final List<User> items;
  final int? nextCursor;
  final bool hasMore;
  final int limit;
  final int? total;

  const UserPage({
    required this.items,
    this.nextCursor,
    required this.hasMore,
    required this.limit,
    this.total,
  });
}

class UserService {
  static final UserService _instance = UserService._internal();
  factory UserService() => _instance;
  UserService._internal();

  static const int defaultFollowPageLimit = 20;

  final ApiService _apiService = ApiService();

  Future<User> getMe() async {
    final response = await _apiService.get('/users/me');

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      return User.fromJson(data);
    } else {
      throw Exception('Failed to load user profile');
    }
  }

  Future<User> getUser(int id) async {
    final response = await _apiService.get('/users/$id');

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      return User.fromJson(data);
    } else if (response.statusCode == 404) {
      throw const UserNotFoundException();
    } else {
      throw Exception('Failed to load user');
    }
  }

  /// Members whose username starts with [query] (case-insensitive).
  /// The backend requires at least 2 characters and returns at most 20.
  Future<List<User>> searchUsers(String query) async {
    final response = await _apiService.get(
      '/users/search?q=${Uri.encodeQueryComponent(query)}',
    );

    if (response.statusCode == 200) {
      return _parseUserList(response.body);
    } else {
      throw Exception('Failed to search users');
    }
  }

  Future<User> updateMe({String? username, String? email}) async {
    final body = <String, dynamic>{};
    if (username != null) body['username'] = username;
    if (email != null) body['email'] = email;

    final response = await _apiService.put('/users/me', body);

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      return User.fromJson(data);
    } else {
      throw Exception('Failed to update profile');
    }
  }

  Future<void> deleteMe() async {
    final response = await _apiService.delete('/users/me');

    if (response.statusCode != 200) {
      throw Exception('Failed to request account deletion');
    }
    await ActivityDraftService().clearAll(throwOnError: true);
  }

  Future<UserPreferences> getPreferences() async {
    final response = await _apiService.get('/users/me/preferences');

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      return UserPreferences.fromJson(data);
    } else {
      throw Exception('Failed to load preferences');
    }
  }

  Future<UserPreferences> updatePreferences(UserPreferences preferences) async {
    final response = await _apiService.put(
      '/users/me/preferences',
      preferences.toJson(),
    );

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      return UserPreferences.fromJson(data);
    } else {
      debugPrint(
        '[UserService] updatePreferences failed (${response.statusCode})',
      );
      throw Exception('Failed to update preferences');
    }
  }

  /// Loads the health record and decrypts it on the device.
  Future<HealthData?> getHealth() async {
    final response = await _apiService.get('/health');

    if (response.statusCode == 200) {
      final data = json.decode(response.body) as Map<String, dynamic>;
      return _decodeHealth(data);
    } else if (response.statusCode == 404) {
      return null;
    } else {
      throw Exception('Failed to load health data');
    }
  }

  Future<HealthData> createHealth(HealthData health) async {
    final response = await _apiService.post(
      '/health',
      await _encodeHealth(health),
    );

    if (response.statusCode == 201) {
      final data = json.decode(response.body) as Map<String, dynamic>;
      return _decodeHealth(data);
    } else {
      debugPrint('[UserService] createHealth failed (${response.statusCode})');
      throw Exception('Failed to create health record');
    }
  }

  Future<HealthData> updateHealth(HealthData health) async {
    final response = await _apiService.put(
      '/health',
      await _encodeHealth(health),
    );

    if (response.statusCode == 200) {
      final data = json.decode(response.body) as Map<String, dynamic>;
      return _decodeHealth(data);
    } else {
      debugPrint('[UserService] updateHealth failed (${response.statusCode})');
      throw Exception('Failed to update health record');
    }
  }

  Future<Map<String, dynamic>> _encodeHealth(HealthData health) async =>
      health.toJson(
        sensitiveData: await HealthKeyService().encrypt(
          json.encode(health.toSensitiveJson()),
        ),
      );

  Future<HealthData> _decodeHealth(Map<String, dynamic> data) async {
    final version = data['client_key_version'] as int? ?? 1;
    final sensitive = data['sensitive_data'] as String?;
    if (version < HealthData.encryptedKeyVersion || sensitive == null) {
      return HealthData.fromJson(data);
    }
    final decrypted = await HealthKeyService().decrypt(sensitive);
    return HealthData.fromJson(
      data,
      decrypted: json.decode(decrypted) as Map<String, dynamic>,
    );
  }

  Future<void> deleteHealth() async {
    final response = await _apiService.delete('/health');

    if (response.statusCode != 200) {
      throw Exception('Failed to request health data deletion');
    }
  }

  Future<String> uploadPhoto(List<int> bytes, String filename) async {
    final response = await _apiService.uploadFile(
      '/users/me/photo',
      bytes: bytes,
      filename: filename,
      field: 'photo',
    );

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      return data['photo_url'] as String;
    } else {
      throw Exception('Failed to upload photo');
    }
  }

  Future<List<User>> getFollowers(int id, {int? limit, int? cursor}) async {
    final page = await _getFollowPage(
      '/users/$id/followers',
      limit: limit,
      cursor: cursor,
      errorMessage: 'Failed to load followers',
    );
    return page.items;
  }

  Future<UserPage> getFollowersPage(
    int id, {
    int limit = defaultFollowPageLimit,
    int? cursor,
  }) {
    return _getFollowPage(
      '/users/$id/followers',
      limit: limit,
      cursor: cursor,
      errorMessage: 'Failed to load followers',
    );
  }

  Future<List<User>> getAllFollowers(
    int id, {
    int pageSize = defaultFollowPageLimit,
  }) {
    return _getAllFollowPages(
      (cursor) => getFollowersPage(id, limit: pageSize, cursor: cursor),
      errorMessage: 'Failed to load followers',
    );
  }

  Future<List<User>> getFollowing(int id, {int? limit, int? cursor}) async {
    final page = await _getFollowPage(
      '/users/$id/following',
      limit: limit,
      cursor: cursor,
      errorMessage: 'Failed to load following',
    );
    return page.items;
  }

  Future<UserPage> getFollowingPage(
    int id, {
    int limit = defaultFollowPageLimit,
    int? cursor,
  }) {
    return _getFollowPage(
      '/users/$id/following',
      limit: limit,
      cursor: cursor,
      errorMessage: 'Failed to load following',
    );
  }

  Future<List<User>> getAllFollowing(
    int id, {
    int pageSize = defaultFollowPageLimit,
  }) {
    return _getAllFollowPages(
      (cursor) => getFollowingPage(id, limit: pageSize, cursor: cursor),
      errorMessage: 'Failed to load following',
    );
  }

  /// Checks whether [id] follows [targetId] by walking following pages and
  /// stopping as soon as [targetId] is found.
  Future<bool> isFollowing(
    int id,
    int targetId, {
    int pageSize = defaultFollowPageLimit,
  }) async {
    var found = false;
    await _getAllFollowPages(
      (cursor) => getFollowingPage(id, limit: pageSize, cursor: cursor),
      errorMessage: 'Failed to load following',
      stopWhen: (user) {
        if (user.id == targetId) {
          found = true;
          return true;
        }
        return false;
      },
    );
    return found;
  }

  Future<UserPage> _getFollowPage(
    String path, {
    int? limit,
    int? cursor,
    required String errorMessage,
  }) async {
    final params = <String, String>{};
    if (limit != null) params['limit'] = limit.toString();
    if (cursor != null) params['cursor'] = cursor.toString();
    final queryString = params.isEmpty
        ? ''
        : '?${Uri(queryParameters: params).query}';

    final response = await _apiService.get('$path$queryString');

    if (response.statusCode != 200) {
      throw Exception(errorMessage);
    }

    final decoded = json.decode(response.body);
    final items = _parseUserListFromDecoded(decoded);
    final meta = (decoded is Map && decoded['meta'] is Map)
        ? Map<String, dynamic>.from(decoded['meta'] as Map)
        : const <String, dynamic>{};
    final nextCursor = _parseInt(meta['next_cursor']);
    final hasMore = meta['has_more'] == true;
    final metaLimit = _parseInt(meta['limit']) ?? limit ?? items.length;
    final total = _parseInt(meta['total']);

    return UserPage(
      items: items,
      nextCursor: hasMore ? nextCursor : null,
      hasMore: hasMore,
      limit: metaLimit,
      total: total,
    );
  }

  Future<List<User>> _getAllFollowPages(
    Future<UserPage> Function(int? cursor) fetchPage, {
    required String errorMessage,
    bool Function(User user)? stopWhen,
  }) async {
    final results = <User>[];
    final seenIds = <int>{};
    final seenCursors = <int>{};
    int? cursor;

    while (true) {
      final page = await fetchPage(cursor);
      var added = 0;
      for (final user in page.items) {
        if (seenIds.add(user.id)) {
          results.add(user);
          added++;
        }
        if (stopWhen != null && stopWhen(user)) {
          return results;
        }
      }
      if (!page.hasMore) {
        break;
      }
      final nextCursor = page.nextCursor;
      if (page.items.isEmpty ||
          added == 0 ||
          nextCursor == null ||
          !seenCursors.add(nextCursor)) {
        throw Exception(errorMessage);
      }
      cursor = nextCursor;
    }

    return results;
  }

  static int? _parseInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString());
  }

  /// Backend returns either a plain list or the `{ data, meta }` envelope.
  List<User> _parseUserList(String body) {
    return _parseUserListFromDecoded(json.decode(body));
  }

  List<User> _parseUserListFromDecoded(dynamic data) {
    final List<dynamic> list = (data is Map && data.containsKey('data'))
        ? data['data'] as List
        : (data as List? ?? []);
    return list.map((json) => User.fromJson(json)).toList();
  }

  Future<void> followUser(int id) async {
    final response = await _apiService.post('/users/$id/follow', null);

    if (response.statusCode != 201) {
      final message = extractServerErrorMessage(response);
      if (message != null) {
        throw UserFacingException(message);
      }
      debugPrint('[UserService] followUser failed (${response.statusCode})');
      throw Exception('Failed to follow user');
    }
  }

  Future<void> unfollowUser(int id) async {
    final response = await _apiService.delete('/users/$id/follow');

    if (response.statusCode != 200) {
      throw Exception('Failed to unfollow user');
    }
  }
}
