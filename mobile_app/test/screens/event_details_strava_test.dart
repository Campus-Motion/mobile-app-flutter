import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_app/screens/app/events/details.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import '../helpers/fake_tile_provider.dart';

class _FakeUrlLauncher extends UrlLauncherPlatform {
  final List<String> launched = [];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> canLaunch(String url) async => true;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launched.add(url);
    return true;
  }
}

void main() {
  final mock = MockDataService();
  late UrlLauncherPlatform originalLauncher;
  late _FakeUrlLauncher launcher;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    ApiService.mockMode = true;
    mock
      ..requestOverride = null
      ..resetMockOrganizations();
    await AuthService().enterDemoMode();
    originalLauncher = UrlLauncherPlatform.instance;
    launcher = _FakeUrlLauncher();
    UrlLauncherPlatform.instance = launcher;
  });

  tearDown(() async {
    UrlLauncherPlatform.instance = originalLauncher;
    mock.requestOverride = null;
    mock.resetMockOrganizations();
    await AuthService().logout();
    ApiService.mockMode = false;
  });

  Future<void> openDetails(WidgetTester tester, int eventId) async {
    tester.view.physicalSize = const Size(1080, 4200);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: EventDetailsScreen(
          eventId: eventId,
          tileProvider: FakeTileProvider(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'relayed event opens its Strava page instead of Join and hides participants',
    (tester) async {
      // Event 201 is relayed from Lakeside Runners (organization 1).
      await openDetails(tester, 201);

      expect(find.text('Thursday Lake Run'), findsOneWidget);
      expect(find.text('Join Event'), findsNothing);
      expect(find.text('Participants are managed on Strava.'), findsOneWidget);

      await tester.tap(find.text('View on Strava'));
      await tester.pumpAndSettle();

      expect(launcher.launched, [
        'https://www.strava.com/clubs/1001/group_events/201',
      ]);
    },
  );

  testWidgets('relayed event without a valid Strava link hides the button', (
    tester,
  ) async {
    final body =
        json.decode(mock.handleGet('/events/201').body) as Map<String, dynamic>
          ..['strava_url'] = 'https://example.com/not-strava';
    mock.requestOverride = (method, path) =>
        method == 'GET' && path == '/events/201'
        ? http.Response(json.encode(body), 200)
        : null;

    await openDetails(tester, 201);

    expect(find.text('View on Strava'), findsNothing);
    expect(find.text('Join Event'), findsNothing);
    expect(find.text('Participants are managed on Strava.'), findsOneWidget);
  });

  testWidgets('past relayed event keeps View on Strava and trims its link', (
    tester,
  ) async {
    final now = DateTime.now().toUtc();
    final body =
        json.decode(mock.handleGet('/events/201').body) as Map<String, dynamic>
          ..['start_time'] = now
              .subtract(const Duration(days: 2))
              .toIso8601String()
          ..['end_time'] = now
              .subtract(const Duration(days: 1))
              .toIso8601String()
          ..['strava_url'] =
              ' https://www.strava.com/clubs/1001/group_events/201 ';
    mock.requestOverride = (method, path) =>
        method == 'GET' && path == '/events/201'
        ? http.Response(json.encode(body), 200)
        : null;

    await openDetails(tester, 201);
    await tester.tap(find.text('View on Strava'));
    await tester.pumpAndSettle();

    expect(launcher.launched, [
      'https://www.strava.com/clubs/1001/group_events/201',
    ]);
  });

  testWidgets('Campus Motion event keeps the Join flow', (tester) async {
    await openDetails(tester, 102);

    expect(find.text('Join Event'), findsOneWidget);
    expect(find.text('View on Strava'), findsNothing);
    expect(find.text('Participants are managed on Strava.'), findsNothing);
  });
}
