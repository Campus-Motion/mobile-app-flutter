import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:mobile_app/services/activity_draft_service.dart';
import 'api_service.dart';
import 'error_messages.dart';
import '../models/user.dart';
import '../models/user_preferences.dart';
import '../models/health.dart';

class UserNotFoundException implements Exception {
  const UserNotFoundException();

  @override
  String toString() => 'User not found';
}

class UserService {
  static final UserService _instance = UserService._internal();
  factory UserService() => _instance;
  UserService._internal();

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

  Future<HealthData?> getHealth() async {
    final response = await _apiService.get('/health');

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      return HealthData.fromJson(data);
    } else if (response.statusCode == 404) {
      return null;
    } else {
      throw Exception('Failed to load health data');
    }
  }

  Future<HealthData> createHealth(HealthData health) async {
    final response = await _apiService.post('/health', health.toJson());

    if (response.statusCode == 201) {
      final data = json.decode(response.body);
      return HealthData.fromJson(data);
    } else {
      debugPrint('[UserService] createHealth failed (${response.statusCode})');
      throw Exception('Failed to create health record');
    }
  }

  Future<HealthData> updateHealth(HealthData health) async {
    final response = await _apiService.put('/health', health.toJson());

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      return HealthData.fromJson(data);
    } else {
      debugPrint('[UserService] updateHealth failed (${response.statusCode})');
      throw Exception('Failed to update health record');
    }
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

  Future<List<User>> getFollowers(int id) async {
    final response = await _apiService.get('/users/$id/followers');

    if (response.statusCode == 200) {
      return _parseUserList(response.body);
    } else {
      throw Exception('Failed to load followers');
    }
  }

  Future<List<User>> getFollowing(int id) async {
    final response = await _apiService.get('/users/$id/following');

    if (response.statusCode == 200) {
      return _parseUserList(response.body);
    } else {
      throw Exception('Failed to load following');
    }
  }

  /// Backend returns either a plain list or the `{ data, meta }` envelope.
  List<User> _parseUserList(String body) {
    final data = json.decode(body);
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
