import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_app/models/activity.dart';
import 'package:mobile_app/screens/app/activity/details.dart';
import 'package:mobile_app/screens/app/activity/index.dart';
import 'package:mobile_app/screens/app/events/details.dart';
import 'package:mobile_app/screens/app/profile/edit.dart';
import 'package:mobile_app/screens/app/profile/settings.dart';
import 'package:mobile_app/screens/auth/sign_in.dart';
import 'package:mobile_app/screens/auth/sign_up.dart';
import 'package:mobile_app/services/activity_service.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';

import '../helpers/fake_tile_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const failingBody = '{"detail":"SQLSTATE 500 internal error"}';
  final failingResponse = http.Response(failingBody, 500);

  Widget host(Widget home) => MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: const TextScaler.linear(0.6)),
      child: child!,
    ),
    home: home,
  );

  void configureViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  /// Collects all visible [Text] strings under [root] (or the whole tree) and
  /// asserts none leak Dart exception class names, status codes, or raw bodies.
  void expectNoRawErrorText(WidgetTester tester, {Finder? within}) {
    final finder = within != null
        ? find.descendant(of: within, matching: find.byType(Text))
        : find.byType(Text);
    final texts = tester
        .widgetList<Text>(finder)
        .map((t) => t.data ?? '')
        .where((s) => s.isNotEmpty)
        .toList();
    expect(texts, isNotEmpty);
    for (final text in texts) {
      expect(text, isNot(contains('Exception')));
      expect(text, isNot(contains('500')));
      expect(text, isNot(contains('SQLSTATE')));
    }
  }

  setUp(() {
    ApiService.mockMode = true;
    MockDataService().requestOverride = null;
    MockDataService().resetMockHealth();
    MockDataService().resetMockActivities();
  });

  tearDown(() {
    MockDataService().requestOverride = null;
    MockDataService().resetMockHealth();
    MockDataService().resetMockActivities();
    ApiService.mockMode = false;
  });

  group('SignInScreen friendly errors', () {
    testWidgets('shows generic retry message on 500 without raw internals', (
      tester,
    ) async {
      MockDataService().requestOverride = (method, path) =>
          path == '/auth/login' ? failingResponse : null;

      await tester.pumpWidget(host(const SignInScreen()));
      await tester.enterText(find.byType(TextField).at(0), 'robin@epfl.ch');
      await tester.enterText(find.byType(TextField).at(1), 'password123');
      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();

      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text('Could not sign in. Please try again.'), findsOneWidget);
      expectNoRawErrorText(tester, within: find.byType(SnackBar));
    });

    testWidgets('shows server user-facing message on 401', (tester) async {
      MockDataService().requestOverride = (method, path) =>
          path == '/auth/login'
          ? http.Response(
              json.encode({'message': 'Invalid email or password.'}),
              401,
            )
          : null;

      await tester.pumpWidget(host(const SignInScreen()));
      await tester.enterText(find.byType(TextField).at(0), 'robin@epfl.ch');
      await tester.enterText(find.byType(TextField).at(1), 'wrong');
      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();

      expect(find.text('Invalid email or password.'), findsOneWidget);
      expectNoRawErrorText(tester, within: find.byType(SnackBar));
    });

    testWidgets('shows connection message on SocketException', (tester) async {
      MockDataService().requestOverride = (method, path) {
        if (path == '/auth/login') {
          throw const SocketException('Failed host lookup');
        }
        return null;
      };

      await tester.pumpWidget(host(const SignInScreen()));
      await tester.enterText(find.byType(TextField).at(0), 'robin@epfl.ch');
      await tester.enterText(find.byType(TextField).at(1), 'password123');
      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();

      expect(
        find.text('Could not sign in. Check your connection and try again.'),
        findsOneWidget,
      );
      expectNoRawErrorText(tester, within: find.byType(SnackBar));
    });
  });

  group('SignUpScreen friendly errors', () {
    testWidgets(
      'shows generic retry message on 500 and server message on 409',
      (tester) async {
        configureViewport(tester);
        MockDataService().requestOverride = (method, path) =>
            path == '/auth/register' ? failingResponse : null;

        await tester.pumpWidget(host(const SignUpScreen()));
        await tester.enterText(find.byType(TextField).at(0), 'robin');
        await tester.enterText(find.byType(TextField).at(1), 'robin@epfl.ch');
        await tester.enterText(find.byType(TextField).at(2), 'password123');
        await tester.enterText(find.byType(TextField).at(3), 'password123');
        await tester.ensureVisible(find.byType(Checkbox));
        await tester.tap(find.byType(Checkbox));
        await tester.pump();
        await tester.ensureVisible(find.byType(ElevatedButton));
        await tester.tap(find.byType(ElevatedButton));
        await tester.pumpAndSettle();

        expect(
          find.text('Could not create your account. Please try again.'),
          findsOneWidget,
        );
        expectNoRawErrorText(tester, within: find.byType(SnackBar));

        // Now verify a 409 server user-facing message passes through.
        MockDataService().requestOverride = (method, path) =>
            path == '/auth/register'
            ? http.Response(
                json.encode({'message': 'Email is already registered.'}),
                409,
              )
            : null;
        ScaffoldMessenger.of(
          tester.element(find.byType(SignUpScreen)),
        ).hideCurrentSnackBar();
        await tester.pumpAndSettle();

        await tester.tap(find.byType(ElevatedButton));
        await tester.pumpAndSettle();

        expect(find.text('Email is already registered.'), findsOneWidget);
        expectNoRawErrorText(tester, within: find.byType(SnackBar));
      },
    );
  });

  group('ProfileEditScreen friendly errors', () {
    testWidgets('shows friendly message on load failure', (tester) async {
      configureViewport(tester);
      MockDataService().requestOverride = (method, path) =>
          path == '/users/me' ? failingResponse : null;

      await tester.pumpWidget(host(const ProfileEditScreen()));
      await tester.pumpAndSettle();

      expect(
        find.text('Could not load your profile. Please try again.'),
        findsOneWidget,
      );
      expectNoRawErrorText(tester, within: find.byType(SnackBar));
    });

    testWidgets('shows friendly message on save failure and timeout', (
      tester,
    ) async {
      configureViewport(tester);
      await tester.pumpWidget(host(const ProfileEditScreen()));
      await tester.pumpAndSettle();

      // Failing PUT /health returns 500 with raw body
      MockDataService().requestOverride = (method, path) =>
          method == 'PUT' && path == '/health' ? failingResponse : null;

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(
        find.text('Could not save your profile. Please try again.'),
        findsOneWidget,
      );
      expectNoRawErrorText(tester, within: find.byType(SnackBar));

      // Timeout on PUT /health shows connection prompt
      ScaffoldMessenger.of(
        tester.element(find.byType(ProfileEditScreen)),
      ).hideCurrentSnackBar();
      await tester.pumpAndSettle();
      MockDataService().requestOverride = (method, path) {
        if (method == 'PUT' && path == '/health') {
          throw TimeoutException('timed out');
        }
        return null;
      };

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Could not save your profile. Check your connection and try again.',
        ),
        findsOneWidget,
      );
      expectNoRawErrorText(tester, within: find.byType(SnackBar));
    });
  });

  group('ProfileSettingsScreen friendly errors', () {
    testWidgets(
      'shows friendly message when deleting health data or account fails',
      (tester) async {
        configureViewport(tester);
        await tester.pumpWidget(host(const ProfileSettingsScreen()));
        await tester.pumpAndSettle();

        MockDataService().requestOverride = (method, path) =>
            method == 'DELETE' ? failingResponse : null;

        await tester.ensureVisible(find.text('Delete Health Data'));
        await tester.tap(find.text('Delete Health Data'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Request deletion'));
        await tester.pumpAndSettle();

        expect(
          find.text(
            'Could not request health data deletion. Please try again.',
          ),
          findsOneWidget,
        );
        expectNoRawErrorText(tester, within: find.byType(SnackBar));

        ScaffoldMessenger.of(
          tester.element(find.byType(ProfileSettingsScreen)),
        ).hideCurrentSnackBar();
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Delete Account'));
        await tester.tap(find.text('Delete Account'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Request deletion'));
        await tester.pumpAndSettle();

        expect(
          find.text('Could not request account deletion. Please try again.'),
          findsOneWidget,
        );
        expectNoRawErrorText(tester, within: find.byType(SnackBar));
      },
    );
  });

  group('EventDetailsScreen friendly errors', () {
    testWidgets('shows friendly error when loading event fails', (
      tester,
    ) async {
      configureViewport(tester);
      MockDataService().requestOverride = (method, path) =>
          path == '/events/101' ? failingResponse : null;

      await tester.pumpWidget(
        host(
          EventDetailsScreen(eventId: 101, tileProvider: FakeTileProvider()),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Could not load event details. Please try again.'),
        findsOneWidget,
      );
      expectNoRawErrorText(tester);
    });

    testWidgets('shows friendly error when joining event fails', (
      tester,
    ) async {
      configureViewport(tester);
      await tester.pumpWidget(
        host(
          EventDetailsScreen(eventId: 102, tileProvider: FakeTileProvider()),
        ),
      );
      await tester.pumpAndSettle();

      MockDataService().requestOverride = (method, path) =>
          method == 'POST' && path == '/events/102/participants'
          ? failingResponse
          : null;

      await tester.ensureVisible(find.text('Join Event'));
      await tester.tap(find.text('Join Event'));
      await tester.pumpAndSettle();

      expect(
        find.text('Could not join the event. Please try again.'),
        findsOneWidget,
      );
      expectNoRawErrorText(tester, within: find.byType(SnackBar));
    });

    testWidgets('shows friendly error when importing event route fails', (
      tester,
    ) async {
      configureViewport(tester);
      MockDataService().clearEventWaypoints(104);
      final fakeFit = XFile.fromData(
        Uint8List.fromList([1, 2, 3]),
        name: 'route.fit',
        path: 'route.fit',
      );

      await tester.pumpWidget(
        host(
          EventDetailsScreen(
            eventId: 104,
            tileProvider: FakeTileProvider(),
            pickFitFile: () async => fakeFit,
          ),
        ),
      );
      await tester.pumpAndSettle();

      MockDataService().requestOverride = (method, path) =>
          method == 'UPLOAD' && path == '/events/104/import-fit'
          ? failingResponse
          : null;

      await tester.ensureVisible(find.text('Add GPS route (.fit)'));
      await tester.tap(find.text('Add GPS route (.fit)'));
      await tester.pumpAndSettle();

      expect(
        find.text('Could not import the route. Please try again.'),
        findsOneWidget,
      );
      expectNoRawErrorText(tester, within: find.byType(SnackBar));
    });
  });

  group('ActivityDetailsScreen friendly errors', () {
    testWidgets(
      'shows friendly error when updating, deleting, or attaching FIT fails',
      (tester) async {
        configureViewport(tester);
        final fakeFit = XFile.fromData(
          Uint8List.fromList([1, 2, 3]),
          name: 'track.fit',
          path: 'track.fit',
        );

        final manual = await ActivityService().createActivity(
          Activity(
            id: 0,
            title: 'Campus Jog',
            type: 'run',
            userId: 1,
            isPublic: false,
            createdAt: DateTime.now(),
            duration: 30.0,
            distanceKm: 4.5,
          ),
        );
        final id = manual.id;

        await tester.pumpWidget(
          host(
            ActivityDetailsScreen(
              activityId: id,
              tileProvider: FakeTileProvider(),
              pickFitFile: () async => fakeFit,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Failing edit (PUT /activities/<id>)
        MockDataService().requestOverride = (method, path) =>
            method == 'PUT' && path == '/activities/$id'
            ? failingResponse
            : null;

        await tester.tap(find.byTooltip('Edit'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Save'));
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        expect(
          find.text('Could not update the activity. Please try again.'),
          findsOneWidget,
        );
        expectNoRawErrorText(tester, within: find.byType(SnackBar));

        ScaffoldMessenger.of(
          tester.element(find.byType(ActivityDetailsScreen)),
        ).hideCurrentSnackBar();
        await tester.pumpAndSettle();

        // 2. Failing delete (DELETE /activities/<id>)
        MockDataService().requestOverride = (method, path) =>
            method == 'DELETE' && path == '/activities/$id'
            ? failingResponse
            : null;

        await tester.tap(find.byTooltip('Delete'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();

        expect(
          find.text('Could not delete the activity. Please try again.'),
          findsOneWidget,
        );
        expectNoRawErrorText(tester, within: find.byType(SnackBar));

        ScaffoldMessenger.of(
          tester.element(find.byType(ActivityDetailsScreen)),
        ).hideCurrentSnackBar();
        await tester.pumpAndSettle();

        // 3. Failing FIT attach (UPLOAD + fallback PUT both fail)
        MockDataService().requestOverride = (method, path) =>
            (method == 'UPLOAD' && path == '/activities/$id/fit') ||
                (method == 'PUT' && path == '/activities/$id')
            ? failingResponse
            : null;

        await tester.ensureVisible(find.text('Attach a .fit file'));
        await tester.tap(find.text('Attach a .fit file'));
        await tester.pumpAndSettle();

        expect(
          find.text('Could not attach the FIT file. Please try again.'),
          findsOneWidget,
        );
        expectNoRawErrorText(tester, within: find.byType(SnackBar));
      },
    );
  });

  group('ActivityIndexScreen friendly errors', () {
    testWidgets('shows friendly error when loading events fails', (
      tester,
    ) async {
      configureViewport(tester);
      MockDataService().requestOverride = (method, path) =>
          method == 'GET' && path == '/users/me/events'
          ? failingResponse
          : null;

      await tester.pumpWidget(host(const ActivityIndexScreen()));
      await tester.pumpAndSettle();

      expect(
        find.text('Could not load events. Please try again.'),
        findsOneWidget,
      );
      expectNoRawErrorText(tester, within: find.byType(SnackBar));

      // The Events tab keeps the error with a retry instead of an empty list.
      await tester.tap(find.text('Events'));
      await tester.pumpAndSettle();
      expect(find.text('No upcoming events'), findsNothing);
      expect(find.text('Retry'), findsOneWidget);

      MockDataService().requestOverride = null;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Retry'), findsNothing);
      expect(find.text('My upcoming events'), findsOneWidget);
    });

    testWidgets(
      'shows friendly error when logging activity or importing FIT fails',
      (tester) async {
        configureViewport(tester);
        final fakeFit = XFile.fromData(
          Uint8List.fromList([1, 2, 3]),
          name: 'run.fit',
          path: 'run.fit',
        );

        await tester.pumpWidget(
          host(ActivityIndexScreen(pickFitFile: () async => fakeFit)),
        );
        await tester.pumpAndSettle();

        // Open Log Activity bottom sheet
        await tester.tap(find.byType(FloatingActionButton));
        await tester.pumpAndSettle();

        // 1. Failing FIT import (500)
        MockDataService().requestOverride = (method, path) =>
            method == 'UPLOAD' && path == '/activities/import-fit'
            ? failingResponse
            : null;

        await tester.tap(find.text('Import a .FIT file'));
        await tester.pumpAndSettle();

        expect(
          find.text('Could not import the FIT file. Please try again.'),
          findsOneWidget,
        );
        expectNoRawErrorText(tester, within: find.byType(SnackBar));

        ScaffoldMessenger.of(
          tester.element(find.byType(ActivityIndexScreen)),
        ).hideCurrentSnackBar();
        await tester.pumpAndSettle();

        // 2. Failing manual log activity (POST /activities returns 500)
        MockDataService().requestOverride = (method, path) =>
            method == 'POST' && path == '/activities' ? failingResponse : null;

        final durationField = find.ancestor(
          of: find.text('Duration (minutes)'),
          matching: find.byType(TextFormField),
        );
        await tester.enterText(durationField, '30');
        await tester.ensureVisible(find.text('Save Activity'));
        await tester.tap(find.text('Save Activity'));
        await tester.pumpAndSettle();

        expect(
          find.text('Could not log the activity. Please try again.'),
          findsOneWidget,
        );
        expectNoRawErrorText(tester, within: find.byType(SnackBar));
      },
    );
  });
}
