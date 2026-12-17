import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_app/models/activity.dart';
import 'package:mobile_app/models/fit_import_exception.dart';
import 'package:mobile_app/models/health.dart';
import 'package:mobile_app/models/user_preferences.dart';
import 'package:mobile_app/services/activity_service.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/error_messages.dart';
import 'package:mobile_app/services/event_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';
import 'package:mobile_app/services/user_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('friendlyErrorMessage', () {
    test('returns controlled UserFacingException messages directly', () {
      expect(
        friendlyErrorMessage(
          const UserFacingException('Invalid email or password.'),
          action: 'Could not sign in',
        ),
        'Invalid email or password.',
      );
      expect(
        friendlyErrorMessage(
          const FitImportException('Please select a .fit file.'),
          action: 'Could not import the FIT file',
        ),
        'Please select a .fit file.',
      );
    });

    test('returns connection message for network errors and timeouts', () {
      final networkErrors = <Object>[
        const SocketException('Failed host lookup: api.campusmotion.ch'),
        const HttpException(
          'Connection closed before full header was received',
        ),
        const HandshakeException('Handshake error in client'),
        http.ClientException('XMLHttpRequest error'),
        TimeoutException('Request timed out'),
      ];

      for (final error in networkErrors) {
        expect(
          friendlyErrorMessage(error, action: 'Could not save your profile'),
          'Could not save your profile. Check your connection and try again.',
        );
        expect(
          friendlyErrorMessage(error),
          'Check your connection and try again.',
        );
      }
    });

    test('returns generic retry message for unexpected errors', () {
      final unexpected = <Object>[
        Exception('Failed to update health record: 500 - {"sql":"err"}'),
        const FormatException('Unexpected character'),
        StateError('Bad state'),
      ];

      for (final error in unexpected) {
        final withAction = friendlyErrorMessage(
          error,
          action: 'Could not save your profile',
        );
        expect(withAction, 'Could not save your profile. Please try again.');
        expect(withAction, isNot(contains('Exception')));
        expect(withAction, isNot(contains('500')));

        expect(
          friendlyErrorMessage(error),
          'Something went wrong. Please try again.',
        );
      }
    });
  });

  group('extractServerErrorMessage', () {
    test('returns trimmed message for 4xx JSON responses', () {
      final response = http.Response(
        json.encode({'message': '  Email already in use  '}),
        409,
      );
      expect(extractServerErrorMessage(response), 'Email already in use');
    });

    test('ignores 5xx responses and malformed bodies', () {
      expect(
        extractServerErrorMessage(
          http.Response(json.encode({'message': 'SQLSTATE 500'}), 500),
        ),
        isNull,
      );
      expect(
        extractServerErrorMessage(
          http.Response('<html>Bad Request</html>', 400),
        ),
        isNull,
      );
      expect(
        extractServerErrorMessage(
          http.Response(json.encode({'message': '   '}), 400),
        ),
        isNull,
      );
    });
  });

  group('checkResponse', () {
    test('returns normally for 2xx responses', () {
      expect(
        () => checkResponse(http.Response('{}', 200), 'load data', 'Test'),
        returnsNormally,
      );
      expect(
        () => checkResponse(http.Response('{}', 201), 'create item', 'Test'),
        returnsNormally,
      );
    });

    test('throws UserFacingException with server message on 4xx JSON', () {
      final response = http.Response(
        json.encode({'message': 'Club id already used'}),
        409,
      );
      expect(
        () => checkResponse(response, 'approve the proposal', 'AdminService'),
        throwsA(
          isA<UserFacingException>().having(
            (e) => e.message,
            'message',
            'Club id already used',
          ),
        ),
      );
    });

    test('throws generic Exception on 5xx or 4xx without message', () {
      expect(
        () => checkResponse(
          http.Response('error', 500),
          'load proposals',
          'AdminService',
        ),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'toString',
            'Exception: Could not load proposals',
          ),
        ),
      );
      expect(
        () => checkResponse(
          http.Response('not json', 400),
          'send the proposal',
          'OrganizationService',
        ),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'toString',
            'Exception: Could not send the proposal',
          ),
        ),
      );
    });
  });

  group('service exceptions omit raw status codes and response bodies', () {
    setUp(() {
      ApiService.mockMode = true;
      MockDataService().requestOverride = null;
    });

    tearDown(() {
      MockDataService().requestOverride = null;
      ApiService.mockMode = false;
    });

    const rawBody = '{"detail":"internal-sql-stack-trace"}';

    Future<void> expectNoRawDetails(Future<Object?> Function() call) async {
      Object? caught;
      try {
        await call();
      } catch (e) {
        caught = e;
      }
      expect(caught, isNotNull);
      final text = caught.toString();
      expect(text, isNot(contains('500')));
      expect(text, isNot(contains('503')));
      expect(text, isNot(contains('internal-sql-stack-trace')));
    }

    test(
      'UserService health and preferences failures omit body and status',
      () async {
        MockDataService().requestOverride = (_, _) =>
            http.Response(rawBody, 500);
        final health = HealthData(
          born: '2001-05-10',
          weightKg: 70,
          heightCm: 175,
          consentGivenAt: DateTime.utc(2026, 1, 1),
          retainUntil: '2028-01-01',
        );

        await expectNoRawDetails(() => UserService().createHealth(health));
        await expectNoRawDetails(() => UserService().updateHealth(health));
        await expectNoRawDetails(
          () => UserService().updatePreferences(UserPreferences.empty()),
        );
      },
    );

    test(
      'ActivityService createActivity and importFit omit body and status',
      () async {
        MockDataService().requestOverride = (_, _) =>
            http.Response(rawBody, 503);
        final activity = Activity(
          id: 0,
          title: 'Morning run',
          type: 'run',
          userId: 1,
          isPublic: false,
          createdAt: DateTime.utc(2026, 1, 1),
        );

        await expectNoRawDetails(
          () => ActivityService().createActivity(activity),
        );
        await expectNoRawDetails(() => ActivityService().importFit([1, 2, 3]));
      },
    );

    test(
      'EventService addEventTrack omits status and joinEvent surfaces 4xx message',
      () async {
        MockDataService().requestOverride = (_, _) =>
            http.Response(rawBody, 500);
        await expectNoRawDetails(
          () => EventService().addEventTrack(104, [1, 2, 3]),
        );

        MockDataService().requestOverride = (_, _) =>
            http.Response(json.encode({'message': 'Event is full.'}), 409);
        await expectLater(
          EventService().joinEvent(101),
          throwsA(
            isA<UserFacingException>().having(
              (e) => e.message,
              'message',
              'Event is full.',
            ),
          ),
        );
      },
    );

    test(
      'AuthService preserves 4xx server messages and hides 5xx details',
      () async {
        MockDataService().requestOverride = (_, _) =>
            http.Response(json.encode({'message': 'Account is locked.'}), 403);
        await expectLater(
          AuthService().login('robin@epfl.ch', 'secret'),
          throwsA(
            isA<UserFacingException>().having(
              (e) => e.message,
              'message',
              'Account is locked.',
            ),
          ),
        );

        MockDataService().requestOverride = (_, _) =>
            http.Response(rawBody, 500);
        await expectNoRawDetails(
          () => AuthService().login('robin@epfl.ch', 'secret'),
        );
        await expectNoRawDetails(
          () => AuthService().register(
            'robin',
            'robin@epfl.ch',
            'secret',
            termsAcceptedAt: DateTime.utc(2026, 4, 1),
            termsVersion: '1.0',
          ),
        );
      },
    );
  });
}
