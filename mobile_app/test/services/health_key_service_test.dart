import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile_app/models/health.dart';
import 'package:mobile_app/services/activity_draft_service.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/health_key_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';
import 'package:mobile_app/services/user_service.dart';

const _password = 'CampusRun2026!';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final keys = HealthKeyService();
  final mockData = MockDataService();
  final requests = <http.Request>[];

  /// The mock data store acting as the real backend, with a working sign-in.
  MockClient server() => MockClient((request) async {
    requests.add(request);
    final path = request.url.path;
    if (path == '/auth/login') {
      return http.Response(json.encode({'access_token': 'jwt'}), 200);
    }
    return switch (request.method) {
      'GET' => mockData.handleGet(path),
      'POST' => mockData.handlePost(path, request.body),
      'PUT' => mockData.handlePut(path, request.body),
      'DELETE' => mockData.handleDelete(path),
      _ => http.Response('', 405),
    };
  });

  Future<T> online<T>(Future<T> Function() body) =>
      http.runWithClient(body, server);

  Future<void> signInAgain(String password) => online(() async {
    await keys.erase();
    await AuthService().login('robin.doe@epfl.ch', password);
  });

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    ActivityDraftService().setStorageForTesting(const FlutterSecureStorage());
    ApiService.mockMode = false;
    HealthKeyService.iterations = 1000;
    mockData
      ..requestOverride = null
      ..setMockUserProfile(userId: 1)
      ..resetMockHealth();
    requests.clear();
    await keys.erase();
  });

  tearDown(() async {
    await keys.erase();
    mockData.resetMockHealth();
    await ApiService().clearToken();
    AuthService().clearCurrentUser();
  });

  test(
    'sign-in encrypts a plaintext record, and the next sign-in opens it',
    () async {
      await signInAgain(_password);

      final stored = (await online(() async {
        final response = await ApiService().get('/health');
        return json.decode(response.body) as Map<String, dynamic>;
      }));
      expect(stored['client_key_version'], HealthData.encryptedKeyVersion);
      for (final field in ['born', 'weight_kg', 'height_cm']) {
        expect(stored.containsKey(field), isFalse, reason: field);
      }
      expect(json.encode(stored), isNot(contains('2002-04-12')));
      expect(json.encode(stored), isNot(contains('68.5')));
      final putBody = requests
          .lastWhere((r) => r.method == 'PUT' && r.url.path == '/health')
          .body;
      expect(putBody, isNot(contains('2002-04-12')));
      expect(putBody, isNot(contains('68.5')));

      await signInAgain(_password);
      final health = await online(UserService().getHealth);
      expect(health!.born, '2002-04-12');
      expect(health.weightKg, 68.5);
      expect(health.heightCm, 178.0);
    },
  );

  test('after Change Password the new password opens the record', () async {
    await signInAgain(_password);
    await online(
      () => AuthService().changePassword(_password, 'NewPassword2026!'),
    );
    final passwordRequest = requests.singleWhere(
      (r) => r.url.path == '/auth/password',
    );
    final body = json.decode(passwordRequest.body) as Map<String, dynamic>;
    expect(body['key_envelope'], isA<String>());

    await signInAgain('NewPassword2026!');
    expect(requests.where((r) => r.method == 'DELETE'), isEmpty);
    final health = await online(UserService().getHealth);
    expect(health!.weightKg, 68.5);
  });

  test('a mistyped current password does not re-wrap the key', () async {
    await signInAgain(_password);
    await keys.erase();

    await expectLater(
      online(() => keys.rewrap('wrong-password', 'NewPassword2026!')),
      throwsA(anything),
    );
  });

  test(
    'an envelope the password cannot open is replaced and its record deleted',
    () async {
      await signInAgain(_password);
      requests.clear();

      // The password was reset elsewhere, so the old envelope no longer opens.
      await signInAgain('ResetPassword2026!');

      expect(
        requests.map((r) => '${r.method} ${r.url.path}'),
        containsAllInOrder([
          'GET /users/me/key-envelope',
          'DELETE /health',
          'PUT /users/me/key-envelope',
        ]),
      );
      expect(await online(UserService().getHealth), isNull);
    },
  );

  test(
    'a device that loses the first-envelope race opens the stored envelope',
    () async {
      // Device A signs in first: it stores the envelope and encrypts the record.
      await signInAgain(_password);
      final storedByA = json.decode(
        (await online(() => ApiService().get('/users/me/key-envelope'))).body,
      )['key_envelope'];
      requests.clear();

      // Device B checked before A stored its envelope, so it saw none.
      var envelopeChecks = 0;
      mockData.requestOverride = (method, path) {
        if (method == 'GET' &&
            path == '/users/me/key-envelope' &&
            envelopeChecks++ == 0) {
          return http.Response('', 404);
        }
        return null;
      };
      await signInAgain(_password);

      expect(
        requests.map((r) => '${r.method} ${r.url.path}'),
        containsAllInOrder([
          'GET /users/me/key-envelope',
          'POST /users/me/key-envelope',
          'GET /users/me/key-envelope',
        ]),
      );
      mockData.requestOverride = null;
      final stored = json.decode(
        (await online(() => ApiService().get('/users/me/key-envelope'))).body,
      )['key_envelope'];
      expect(stored, storedByA);
      // Device B uses A's key, so it reads the record A encrypted.
      final health = await online(UserService().getHealth);
      expect(health!.weightKg, 68.5);
    },
  );

  test('a wrong key fails to decrypt instead of returning values', () async {
    keys.useDemoKey();
    final sealed = await keys.encrypt('{"weight_kg":68.5}');

    await signInAgain(_password);
    await expectLater(keys.decrypt(sealed), throwsA(anything));
  });

  test('sign-out erases the key from secure storage', () async {
    const storage = FlutterSecureStorage();
    await signInAgain(_password);
    expect(await storage.read(key: 'health_data_key'), isNotNull);

    await online(AuthService().logout);
    expect(await storage.read(key: 'health_data_key'), isNull);
    await expectLater(keys.encrypt('{}'), throwsA(anything));
  });

  test('mock mode never sends a key envelope', () async {
    ApiService.mockMode = true;
    await AuthService().login('robin.doe@epfl.ch', _password);

    final health = await UserService().getHealth();
    expect(health!.weightKg, 68.5);
    expect(await keys.rewrap(_password, 'NewPassword2026!'), isNull);
    expect(requests, isEmpty);
  });
}
