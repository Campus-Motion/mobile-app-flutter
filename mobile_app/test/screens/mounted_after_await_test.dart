import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile_app/models/user_preferences.dart';
import 'package:mobile_app/screens/app/profile/edit.dart';
import 'package:mobile_app/screens/app/profile/settings.dart';
import 'package:mobile_app/screens/app/social/index.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';

const _jsonHeaders = {'content-type': 'application/json'};

/// Pumps [screen], holds the request answered by [gated] open, removes the
/// screen, then answers it. The screen must ignore the late answer.
Future<void> _leaveBeforeAnswer(
  WidgetTester tester, {
  required Widget screen,
  required bool Function(http.Request) gated,
  required http.Response answer,
}) async {
  final gate = Completer<http.Response>();
  await http.runWithClient(
    () async {
      await tester.pumpWidget(MaterialApp(home: screen));
      await tester.pumpWidget(const SizedBox());
      gate.complete(answer);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
    },
    () => MockClient((request) async {
      if (gated(request)) return gate.future;
      if (request.url.path.endsWith('/following')) {
        return http.Response('[]', 200, headers: _jsonHeaders);
      }
      return http.Response('', 404);
    }),
  );
  expect(tester.takeException(), isNull);
}

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    ApiService.mockMode = false;
  });

  tearDown(() async {
    await ApiService().clearToken();
    ApiService.mockMode = false;
  });

  group('Screens ignore a response that arrives after they are closed', () {
    testWidgets('Settings, when preferences load', (tester) async {
      await _leaveBeforeAnswer(
        tester,
        screen: const ProfileSettingsScreen(),
        gated: (r) => r.url.path == '/users/me/preferences',
        answer: http.Response(
          json.encode(UserPreferences.empty().toJson()),
          200,
          headers: _jsonHeaders,
        ),
      );
    });

    testWidgets('Settings, when preferences fail to load', (tester) async {
      await _leaveBeforeAnswer(
        tester,
        screen: const ProfileSettingsScreen(),
        gated: (r) => r.url.path == '/users/me/preferences',
        answer: http.Response('', 404),
      );
    });

    testWidgets('Edit Profile, when the profile loads', (tester) async {
      await _leaveBeforeAnswer(
        tester,
        screen: const ProfileEditScreen(),
        gated: (r) => r.url.path == '/users/me',
        answer: http.Response(
          json.encode({
            'id': 1,
            'username': 'robin',
            'email': 'robin@epfl.ch',
            'role': 'user',
            'created_at': '2026-01-01T00:00:00Z',
          }),
          200,
          headers: _jsonHeaders,
        ),
      );
    });

    testWidgets('Social, when the followers load', (tester) async {
      ApiService.mockMode = true;
      await AuthService().enterDemoMode();
      ApiService.mockMode = false;

      await _leaveBeforeAnswer(
        tester,
        screen: const SocialIndexScreen(),
        gated: (r) => r.url.path.endsWith('/followers'),
        answer: http.Response('[]', 200, headers: _jsonHeaders),
      );
    });
  });
}
