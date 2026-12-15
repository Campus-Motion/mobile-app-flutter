import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:mobile_app/services/activity_draft_service.dart';
import 'package:mobile_app/services/activity_service.dart';
import 'user_service.dart';
import 'api_service.dart';
import 'error_messages.dart';
import 'health_key_service.dart';
import 'mock_data_service.dart';
import '../models/health.dart';
import '../models/user.dart';

class AuthService {
  static final AuthService _instance = AuthService._internal();
  factory AuthService() => _instance;
  AuthService._internal();

  final ApiService _apiService = ApiService();
  User? _currentUser;

  /// Token of a demo session. Never stored and never sent to the real API.
  static const String demoToken = 'mock-demo-session-token';

  User? get currentUser => _currentUser;

  /// Clears the cached user when the session expires on the server.
  void clearCurrentUser() {
    _currentUser = null;
  }

  bool get _inDemoSession => _apiService.token == demoToken;

  /// Activates the developer mock bypass and sets up a local demo session.
  /// Any real session ends first and the stored token is always cleared, even
  /// one that could not be read at startup, so it cannot be restored later.
  /// The demo session ends at [logout] or when a real sign-in starts.
  Future<User> enterDemoMode() async {
    if (_apiService.isAuthenticated && !_inDemoSession) await logout();
    await _apiService.clearToken();
    await ActivityDraftService().clearAll();
    _apiService.enableMockMode();
    MockDataService().setMockUserProfile(userId: 1);
    await _apiService.setToken(demoToken, persist: false);
    final user = await UserService().getMe();
    _currentUser = user;
    return user;
  }

  /// Switches between demo profiles (1 = Organizer Robin.Doe, 2 = Participant Camille.B)
  /// while in mock mode.
  Future<User> switchDemoUser(int userId) async {
    _apiService.enableMockMode();
    MockDataService().setMockUserProfile(userId: userId);
    final user = await UserService().getMe();
    _currentUser = user;
    return user;
  }

  /// Restores a stored session on app startup.
  /// Returns true if a stored token exists and [getProfile] succeeds.
  Future<bool> restoreSession() async {
    final storedToken = await _apiService.loadStoredToken();
    if (storedToken == null || storedToken.isEmpty) {
      return false;
    }
    if (storedToken == demoToken ||
        (!ApiService.mockMode && storedToken == MockDataService.loginToken)) {
      await _apiService.clearToken();
      _currentUser = null;
      return false;
    }
    final user = await getProfile();
    if (user != null) {
      unawaited(
        ActivityDraftService().syncPendingActivities(
          ActivityService().createActivity,
          userId: user.id,
        ),
      );
      return true;
    }
    await _apiService.clearToken();
    _currentUser = null;
    return false;
  }

  Future<User?> getProfile() async {
    try {
      final user = await UserService().getMe();
      _currentUser = user;
      return user;
    } catch (e) {
      return null;
    }
  }

  Future<User> login(String email, String password) async {
    if (_inDemoSession) await logout();
    final response = await _apiService.post('/auth/login', {
      'email': email,
      'password': password,
    });

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      final token = data['access_token'] as String;
      await _apiService.setToken(token);

      // Fetch the current user profile
      final user = await UserService().getMe();
      _currentUser = user;
      try {
        await HealthKeyService().unlock(password);
        await _encryptPlaintextHealth();
      } catch (_) {
        // Sign-in still succeeds; health data stays locked until the next one.
        debugPrint('[AuthService] health data key unavailable');
      }
      final clearedPrevious = await ActivityDraftService().clearOtherUsersData(
        user.id,
      );
      if (!clearedPrevious) {
        debugPrint(
          '[AuthService] Deferred cleanup of previous account local workout data',
        );
      }
      return user;
    }
    // Rejections such as wrong credentials are shown, never bypassed.
    final message = extractServerErrorMessage(response);
    if (message != null) {
      throw UserFacingException(message);
    }
    if (response.statusCode >= 400 && response.statusCode < 500) {
      throw const UserFacingException('Invalid email or password.');
    }
    debugPrint('[AuthService] login failed (${response.statusCode})');
    throw Exception('Failed to sign in');
  }

  Future<void> register(
    String username,
    String email,
    String password, {
    required DateTime termsAcceptedAt,
    required String termsVersion,
  }) async {
    if (_inDemoSession) await logout();
    final response = await _apiService.post('/auth/register', {
      'username': username,
      'email': email,
      'password': password,
      'terms_accepted_at': termsAcceptedAt.toUtc().toIso8601String(),
      'terms_version': termsVersion,
    });

    if (response.statusCode == 201) {
      return;
    } else {
      final message = extractServerErrorMessage(response);
      if (message != null) {
        throw UserFacingException(message);
      }
      debugPrint('[AuthService] register failed (${response.statusCode})');
      throw Exception('Registration failed');
    }
  }

  /// Saves a version 1 (plaintext) health record again, encrypted, once the
  /// data key is available.
  Future<void> _encryptPlaintextHealth() async {
    final health = await UserService().getHealth();
    if (health == null ||
        (health.clientKeyVersion ?? 1) >= HealthData.encryptedKeyVersion) {
      return;
    }
    await UserService().updateHealth(health);
  }

  Future<void> changePassword(
    String currentPassword,
    String newPassword,
  ) async {
    // The health data key, re-wrapped for the new password, is saved in the
    // same request so the two cannot drift apart.
    String? keyEnvelope;
    try {
      keyEnvelope = await HealthKeyService().rewrap(
        currentPassword,
        newPassword,
      );
    } catch (_) {
      debugPrint('[AuthService] health data key not re-wrapped');
    }
    final response = await _apiService.put('/auth/password', {
      'current_password': currentPassword,
      'new_password': newPassword,
      'key_envelope': ?keyEnvelope,
    });

    if (response.statusCode == 200) {
      return;
    } else {
      final message = extractServerErrorMessage(response);
      if (message != null) {
        throw UserFacingException(message);
      }
      debugPrint(
        '[AuthService] changePassword failed (${response.statusCode})',
      );
      throw Exception('Failed to modify password');
    }
  }

  Future<void> logout() async {
    final wasDemoSession = _inDemoSession;
    final startGeneration = _apiService.sessionGeneration;
    try {
      if (_apiService.isAuthenticated && !wasDemoSession) {
        await _apiService.post('/auth/logout', null);
      }
    } catch (_) {
      // Ignore logout backend failures, proceed to local logout
    } finally {
      final cleared = await _apiService.clearSessionIfCurrent(startGeneration);
      if (cleared) {
        _currentUser = null;
        if (wasDemoSession) _apiService.disableMockMode();
      }
    }
  }
}
