import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/screens/app/profile/edit.dart';
import 'package:mobile_app/screens/app/profile/settings.dart';
import 'package:mobile_app/screens/auth/welcome.dart';
import 'package:mobile_app/services/activity_draft_service.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';
import 'package:mobile_app/services/user_service.dart';
import 'package:share_plus/share_plus.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    ActivityDraftService().setStorageForTesting(const FlutterSecureStorage());
    await ActivityDraftService().clearAll();

    ApiService.mockMode = true;
    ApiService.onSessionExpired = null;
    await ApiService().clearToken();
    AuthService().clearCurrentUser();

    MockDataService().requestOverride = null;
    MockDataService().setMockUserProfile(userId: 1);
    MockDataService().resetMockHealth();
    MockDataService().resetMockActivities();
    MockDataService().resetMockOrganizations();
  });

  tearDown(() async {
    MockDataService().requestOverride = null;
    MockDataService().setMockUserProfile(userId: 1);
    MockDataService().resetMockHealth();
    MockDataService().resetMockActivities();
    MockDataService().resetMockOrganizations();

    await ActivityDraftService().clearAll();
    await ApiService().clearToken();
    AuthService().clearCurrentUser();
    ApiService.onSessionExpired = null;
    ApiService.mockMode = false;
  });

  void configureViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  Future<void> signInMockUser() async {
    await AuthService().login('robin.doe@epfl.ch', 'password123');
    expect(ApiService().isAuthenticated, isTrue);
    expect(AuthService().currentUser?.id, 1);
  }

  /// Opens [ProfileSettingsScreen] pushed on top of a root route so tests can
  /// verify whether navigation clears the back stack.
  Future<void> openSettingsOnStack(
    WidgetTester tester, {
    Future<void> Function(ShareParams params)? shareData,
  }) async {
    configureViewport(tester);
    await tester.pumpWidget(
      MaterialApp(
        // The test font is wider than the real one; scale it down so the
        // existing Primary Goal row fits inside MasterContainer's 450 px width.
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(0.6)),
          child: child!,
        ),
        initialRoute: '/test-root',
        onGenerateRoute: (routeSettings) {
          if (routeSettings.name == '/test-root') {
            return MaterialPageRoute<void>(
              settings: routeSettings,
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            ProfileSettingsScreen(shareData: shareData),
                      ),
                    ),
                    child: const Text('Open Settings'),
                  ),
                ),
              ),
            );
          }
          return AppRoutes.generateRoute(routeSettings);
        },
      ),
    );
    await tester.tap(find.text('Open Settings'));
    await tester.pumpAndSettle();
    expect(find.byType(ProfileSettingsScreen), findsOneWidget);
  }

  Future<void> tapSettingsRow(WidgetTester tester, String label) async {
    final finder = find.text(label);
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  group('Export My Data', () {
    testWidgets(
      'collects user, preferences, health data and activities into one JSON document and passes it to share',
      (tester) async {
        await signInMockUser();
        final sharedCalls = <ShareParams>[];
        await openSettingsOnStack(
          tester,
          shareData: (params) async {
            sharedCalls.add(params);
          },
        );

        final exportRequests = <String>[];
        MockDataService().requestOverride = (method, path) {
          exportRequests.add('$method $path');
          return null;
        };

        await tapSettingsRow(tester, 'Export My Data');

        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(find.textContaining('Could not load'), findsNothing);
        expect(
          exportRequests,
          containsAll([
            'GET /users/me',
            'GET /users/me/preferences',
            'GET /health',
            'GET /activities/export',
            'GET /users/1/followers',
            'GET /users/1/following',
          ]),
        );

        expect(sharedCalls, hasLength(1));
        final params = sharedCalls.single;
        expect(params.subject, 'Campus Motion Data Export');
        expect(params.files, hasLength(1));
        final exportFile = params.files!.single;
        expect(exportFile.mimeType, 'application/json');
        expect(params.fileNameOverrides, hasLength(1));
        expect(
          params.fileNameOverrides!.single,
          matches(RegExp(r'^campus-motion-export-\d{4}-\d{2}-\d{2}\.json$')),
        );

        final jsonText = utf8.decode(await exportFile.readAsBytes());
        final decoded = json.decode(jsonText) as Map<String, dynamic>;
        expect(decoded['app'], 'Campus Motion');
        expect(DateTime.tryParse(decoded['exported_at'] as String), isNotNull);

        final user = decoded['user'] as Map<String, dynamic>;
        expect(user['id'], 1);
        expect(user['username'], 'Robin.Doe');
        expect(user['email'], 'robin.doe@epfl.ch');

        final preferences = decoded['preferences'] as Map<String, dynamic>;
        expect(preferences['goal'], 'stay_active');
        expect(preferences['level'], 'intermediate');
        expect(preferences['intensity'], 'moderate');
        expect(preferences['open_to_groups'], isTrue);
        expect(preferences['open_to_new_sports'], isTrue);
        expect(preferences['max_distance_km'], 15.0);
        expect(preferences['preferred_sports'], [
          'running',
          'trail',
          'cycling',
        ]);

        final healthData = decoded['health_data'] as Map<String, dynamic>;
        expect(healthData['born'], '2002-04-12');
        expect(healthData['client_key_version'], 1);
        expect(healthData['consent_given_at'], isNotNull);
        expect(healthData['retain_until'], isNotNull);
        final sensitive =
            json.decode(healthData['sensitive_data'] as String)
                as Map<String, dynamic>;
        expect(sensitive['weight_kg'], 68.5);
        expect(sensitive['height_cm'], 178.0);

        final activities = decoded['activities'] as List<dynamic>;
        expect(activities, hasLength(8));
        final activityTitles = activities
            .map((a) => (a as Map<String, dynamic>)['title'])
            .toList();
        expect(
          activityTitles,
          containsAll(['Morning Campus Run', 'Campus Trail Walk']),
        );
        expect(decoded.containsKey('workout_draft'), isTrue);
        expect(decoded['pending_activities'], isA<List<dynamic>>());
        expect(decoded['followers'], isA<List<dynamic>>());
        expect(decoded['following'], isA<List<dynamic>>());
        expect(decoded['followed_organizations'], isA<List<dynamic>>());
        expect(decoded['organization_proposals'], isA<List<dynamic>>());
      },
    );

    testWidgets(
      'does not share a silent empty default when an export section fails',
      (tester) async {
        await signInMockUser();
        final sharedCalls = <ShareParams>[];
        await openSettingsOnStack(
          tester,
          shareData: (params) async {
            sharedCalls.add(params);
          },
        );

        var exportEndpointHit = false;
        MockDataService().requestOverride = (method, path) {
          if (method == 'GET' && path == '/activities/export') {
            exportEndpointHit = true;
            return http.Response('{"detail":"server error"}', 500);
          }
          return null;
        };

        await tapSettingsRow(tester, 'Export My Data');

        expect(exportEndpointHit, isTrue);
        expect(sharedCalls, isEmpty);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(
          find.text(
            'Could not load activities for your data export. Please try again.',
          ),
          findsOneWidget,
        );
      },
    );
  });

  group('Delete Health Data', () {
    testWidgets(
      'shows confirmation describing deletion request, does nothing on Cancel, and calls deleteHealth only after Request deletion',
      (tester) async {
        await signInMockUser();
        await openSettingsOnStack(tester);

        expect(await UserService().getHealth(), isNotNull);

        final deleteRequests = <String>[];
        MockDataService().requestOverride = (method, path) {
          if (method == 'DELETE') {
            deleteRequests.add('$method $path');
          }
          return null;
        };

        // Opening the dialog does not delete anything yet.
        await tapSettingsRow(tester, 'Delete Health Data');
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.text('Request health data deletion'), findsOneWidget);
        expect(
          find.text(
            'This sends a request to Campus Motion to delete your stored physical and health data (weight, height, and date of birth).',
          ),
          findsOneWidget,
        );
        expect(find.textContaining('permanently delete'), findsNothing);
        expect(find.textContaining('cannot be undone'), findsNothing);
        expect(find.text('Cancel'), findsOneWidget);
        expect(find.text('Request deletion'), findsOneWidget);
        expect(deleteRequests, isEmpty);

        // Cancelling dismisses the dialog without calling DELETE /health.
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsNothing);
        expect(deleteRequests, isEmpty);
        expect(await UserService().getHealth(), isNotNull);
        expect(
          find.text('Health data deletion request submitted.'),
          findsNothing,
        );

        // Confirming calls DELETE /health and submits the deletion request.
        await tapSettingsRow(tester, 'Delete Health Data');
        expect(find.byType(AlertDialog), findsOneWidget);

        await tester.tap(find.text('Request deletion'));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(deleteRequests, ['DELETE /health']);
        expect(await UserService().getHealth(), isNull);
        expect(
          find.text('Health data deletion request submitted.'),
          findsOneWidget,
        );
        expect(find.text('Health data deleted successfully.'), findsNothing);
        expect(ApiService().isAuthenticated, isTrue);
        expect(AuthService().currentUser, isNotNull);
        expect(find.byType(ProfileSettingsScreen), findsOneWidget);
      },
    );

    testWidgets(
      'shows a snackbar, keeps the user signed in and does not log out when deleteHealth fails',
      (tester) async {
        await signInMockUser();
        await openSettingsOnStack(tester);

        final recordedCalls = <String>[];
        MockDataService().requestOverride = (method, path) {
          if (method == 'DELETE' && path == '/health') {
            recordedCalls.add('$method $path');
            return http.Response('{"detail":"server error"}', 500);
          }
          if (method == 'POST' && path == '/auth/logout') {
            recordedCalls.add('$method $path');
          }
          return null;
        };

        await tapSettingsRow(tester, 'Delete Health Data');
        await tester.tap(find.text('Request deletion'));
        await tester.pumpAndSettle();

        expect(recordedCalls, ['DELETE /health']);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(
          find.text(
            'Could not request health data deletion. Please try again.',
          ),
          findsOneWidget,
        );
        expect(ApiService().isAuthenticated, isTrue);
        expect(ApiService().token, MockDataService.loginToken);
        expect(AuthService().currentUser?.id, 1);
        expect(await UserService().getHealth(), isNotNull);
        expect(find.byType(ProfileSettingsScreen), findsOneWidget);
        expect(find.byType(WelcomeScreen), findsNothing);
      },
    );
  });

  group('Delete Account', () {
    testWidgets(
      'describes submitting a deletion request without claiming immediate erasure, does nothing on Cancel, and logs out after confirmation',
      (tester) async {
        await signInMockUser();
        await openSettingsOnStack(tester);

        expect(
          Navigator.of(
            tester.element(find.byType(ProfileSettingsScreen)),
          ).canPop(),
          isTrue,
        );

        final lifecycleCalls = <String>[];
        MockDataService().requestOverride = (method, path) {
          if ((method == 'DELETE' && path == '/users/me') ||
              (method == 'POST' && path == '/auth/logout')) {
            lifecycleCalls.add('$method $path');
          }
          return null;
        };

        // Opening the dialog sends no deletion or logout requests.
        await tapSettingsRow(tester, 'Delete Account');
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.text('Request account deletion'), findsOneWidget);
        expect(
          find.text(
            'This submits an account deletion request to Campus Motion, clears local workout drafts from this device, and signs you out. Your account and data are not erased from our servers immediately.',
          ),
          findsOneWidget,
        );
        expect(find.textContaining('immediately erased'), findsNothing);
        expect(find.textContaining('permanently delete'), findsNothing);
        expect(find.text('Permanently Delete'), findsNothing);
        expect(find.text('Cancel'), findsOneWidget);
        expect(find.text('Request deletion'), findsOneWidget);
        expect(lifecycleCalls, isEmpty);

        // Cancelling keeps the user signed in on Settings.
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsNothing);
        expect(lifecycleCalls, isEmpty);
        expect(ApiService().isAuthenticated, isTrue);
        expect(AuthService().currentUser?.id, 1);
        expect(find.byType(ProfileSettingsScreen), findsOneWidget);

        // Confirming calls DELETE /users/me, logs out, and clears the nav stack.
        await tapSettingsRow(tester, 'Delete Account');
        await tester.tap(find.text('Request deletion'));
        await tester.pumpAndSettle();

        expect(lifecycleCalls, ['DELETE /users/me', 'POST /auth/logout']);
        expect(ApiService().isAuthenticated, isFalse);
        expect(ApiService().token, isNull);
        expect(AuthService().currentUser, isNull);
        expect(find.byType(WelcomeScreen), findsOneWidget);
        expect(find.byType(ProfileSettingsScreen), findsNothing);
        expect(find.text('Open Settings'), findsNothing);
        expect(
          Navigator.of(tester.element(find.byType(WelcomeScreen))).canPop(),
          isFalse,
        );
        expect(
          find.text(
            'Account deletion request submitted. Local workout drafts were cleared and you have been signed out.',
          ),
          findsOneWidget,
        );
        expect(find.textContaining('permanently deleted'), findsNothing);
      },
    );

    testWidgets(
      'Edit Profile offers the same deletion below the personal data',
      (tester) async {
        await signInMockUser();
        configureViewport(tester);
        await tester.pumpWidget(
          MaterialApp(
            // Not `home`: AppRoutes.login is '/', which would resolve to it.
            initialRoute: '/test-edit',
            onGenerateRoute: (routeSettings) =>
                routeSettings.name == '/test-edit'
                ? MaterialPageRoute<void>(
                    builder: (_) => const ProfileEditScreen(),
                  )
                : AppRoutes.generateRoute(routeSettings),
          ),
        );
        await tester.pumpAndSettle();

        final lifecycleCalls = <String>[];
        MockDataService().requestOverride = (method, path) {
          if ((method == 'DELETE' && path == '/users/me') ||
              (method == 'POST' && path == '/auth/logout')) {
            lifecycleCalls.add('$method $path');
          }
          return null;
        };

        final deleteButton = find.text('Delete Account');
        expect(
          tester.getTopLeft(deleteButton).dy,
          greaterThan(tester.getTopLeft(find.text('Date of Birth')).dy),
        );
        await tester.ensureVisible(deleteButton);
        await tester.tap(deleteButton);
        await tester.pumpAndSettle();
        expect(find.text('Request account deletion'), findsOneWidget);

        await tester.tap(find.text('Request deletion'));
        await tester.pumpAndSettle();

        expect(lifecycleCalls, ['DELETE /users/me', 'POST /auth/logout']);
        expect(ApiService().isAuthenticated, isFalse);
        expect(find.byType(WelcomeScreen), findsOneWidget);
      },
    );

    testWidgets(
      'Back does not close the loader or Edit Profile while the request runs',
      (tester) async {
        await signInMockUser();
        final storage = _BlockingDraftStorage();
        ActivityDraftService().setStorageForTesting(storage);
        configureViewport(tester);
        await tester.pumpWidget(
          MaterialApp(
            initialRoute: '/test-edit',
            onGenerateRoute: (routeSettings) =>
                routeSettings.name == '/test-edit'
                ? MaterialPageRoute<void>(
                    builder: (_) => const ProfileEditScreen(),
                  )
                : AppRoutes.generateRoute(routeSettings),
          ),
        );
        await tester.pumpAndSettle();

        final deleteButton = find.text('Delete Account');
        await tester.ensureVisible(deleteButton);
        await tester.tap(deleteButton);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Request deletion'));
        try {
          await tester.pump();
          await tester.pump();
          expect(find.byType(CircularProgressIndicator), findsOneWidget);

          // The request is still running (drafts are being cleared): Back is
          // ignored, so the later pop cannot close Edit Profile instead.
          await tester.binding.handlePopRoute();
          await tester.pump();
          expect(find.byType(CircularProgressIndicator), findsOneWidget);
          expect(find.byType(ProfileEditScreen), findsOneWidget);
        } finally {
          // Let the flow finish inside the test, even when an expectation
          // fails, so tearDown does not wait on the held clearing.
          storage.release.complete();
          await tester.pumpAndSettle();
        }
        expect(find.byType(WelcomeScreen), findsOneWidget);
      },
    );

    testWidgets(
      'does not warn about local drafts when the cleanup at sign-out succeeds',
      (tester) async {
        await signInMockUser();
        final storage = _SwitchableFailingDraftStorage();
        ActivityDraftService().setStorageForTesting(storage);
        await openSettingsOnStack(tester);

        // The cleanup inside deleteMe fails; the one run by logout succeeds.
        MockDataService().requestOverride = (method, path) {
          if (method == 'POST' && path == '/auth/logout') {
            storage.failing = false;
          }
          return null;
        };

        await tapSettingsRow(tester, 'Delete Account');
        await tester.tap(find.text('Request deletion'));
        await tester.pumpAndSettle();

        expect(find.byType(WelcomeScreen), findsOneWidget);
        expect(ActivityDraftService().hasPendingErasure, isFalse);
        expect(
          find.text(
            'Account deletion request submitted. Local workout drafts were cleared and you have been signed out.',
          ),
          findsOneWidget,
        );
        expect(find.text('Retry'), findsNothing);
      },
    );

    testWidgets(
      'reports submitted deletion request with Retry when local workout drafts fail to clear',
      (tester) async {
        await signInMockUser();
        ActivityDraftService().setStorageForTesting(_FailingDraftStorage());
        await openSettingsOnStack(tester);

        await tapSettingsRow(tester, 'Delete Account');
        await tester.tap(find.text('Request deletion'));
        await tester.pumpAndSettle();

        expect(find.byType(WelcomeScreen), findsOneWidget);
        expect(
          find.text(
            'Account deletion request submitted, but local workout drafts could not be cleared from this device.',
          ),
          findsOneWidget,
        );
        expect(find.text('Retry'), findsOneWidget);
        expect(find.textContaining('Your account was deleted'), findsNothing);
      },
    );

    testWidgets(
      'shows a snackbar, keeps the user signed in and does not log out when deleteMe fails',
      (tester) async {
        await signInMockUser();
        await openSettingsOnStack(tester);

        final lifecycleCalls = <String>[];
        MockDataService().requestOverride = (method, path) {
          if (method == 'DELETE' && path == '/users/me') {
            lifecycleCalls.add('$method $path');
            return http.Response('{"detail":"server error"}', 500);
          }
          if (method == 'POST' && path == '/auth/logout') {
            lifecycleCalls.add('$method $path');
          }
          return null;
        };

        await tapSettingsRow(tester, 'Delete Account');
        await tester.tap(find.text('Request deletion'));
        await tester.pumpAndSettle();

        expect(lifecycleCalls, ['DELETE /users/me']);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(
          find.text('Could not request account deletion. Please try again.'),
          findsOneWidget,
        );
        expect(ApiService().isAuthenticated, isTrue);
        expect(ApiService().token, MockDataService.loginToken);
        expect(AuthService().currentUser?.id, 1);
        expect(find.byType(ProfileSettingsScreen), findsOneWidget);
        expect(find.byType(WelcomeScreen), findsNothing);
      },
    );
  });
}

/// Holds the first clearing of local drafts until [release] completes, so a
/// test can act while the deletion request is still running. Later clearings,
/// such as the one in tearDown, are not held.
class _BlockingDraftStorage extends FlutterSecureStorage {
  final Completer<void> release = Completer<void>();
  bool _held = false;

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (key == 'workout_local_state' && !_held) {
      _held = true;
      await release.future;
    }
  }
}

/// Fails to clear local drafts while [failing] is true.
class _SwitchableFailingDraftStorage extends FlutterSecureStorage {
  bool failing = true;

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (failing && key == 'workout_local_state') {
      throw StateError('storage unavailable');
    }
  }

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (failing && key == 'workout_local_state') {
      throw StateError('storage unavailable');
    }
  }
}

class _FailingDraftStorage extends FlutterSecureStorage {
  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (key == 'workout_local_state') {
      throw StateError('storage unavailable');
    }
  }

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (key == 'workout_local_state') {
      throw StateError('storage unavailable');
    }
  }
}
