import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/screens/app/heatmap/index.dart';
import 'package:mobile_app/screens/app/profile/index.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';
import 'package:mobile_app/widgets/activity_card.dart';
import 'package:mobile_app/widgets/personal_milestones_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    ApiService.mockMode = true;
    MockDataService().resetMockActivities();
  });

  tearDown(() {
    ApiService.mockMode = false;
  });

  testWidgets(
    'ProfileIndexScreen replaces legacy stat row with My Heatmaps & Statistics button and navigates on tap',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          initialRoute: AppRoutes.profile,
          routes: {
            AppRoutes.profile: (_) => const ProfileIndexScreen(),
            AppRoutes.heatmaps: (_) =>
                HeatmapScreen(loadTracks: (_) async => const []),
            AppRoutes.dashboard: (_) => const Scaffold(body: Text('Dashboard')),
            AppRoutes.trail: (_) => const Scaffold(body: Text('Sport')),
            AppRoutes.social: (_) => const Scaffold(body: Text('Social')),
          },
        ),
      );
      await tester.pumpAndSettle();

      // Legacy profile statistics row is gone
      expect(find.text('Active Time'), findsNothing);

      // New button and cross-sport milestones card are displayed
      expect(find.text('My Heatmaps & Statistics'), findsOneWidget);
      expect(find.byType(PersonalMilestonesCard), findsOneWidget);
      expect(find.text('Personal milestones'), findsOneWidget);
      expect(find.textContaining('Number of activities:'), findsOneWidget);
      expect(find.textContaining('Week Streak:'), findsOneWidget);

      await tester.tap(find.text('My Heatmaps & Statistics'));
      await tester.pumpAndSettle();

      expect(find.byType(HeatmapScreen), findsOneWidget);
    },
  );

  testWidgets(
    'ProfileIndexScreen exposes header icon tooltips and uses ActivityCard.getActivityIcon',
    (tester) async {
      MockDataService().seedMockActivities([
        {
          'id': 1,
          'title': 'Lakeside Morning Run',
          'type': 'run',
          'user_id': 1,
          'is_public': false,
          'duration': 30.0,
          'distance_km': 5.0,
          'created_at': '2026-12-06T09:00:00Z',
        },
        {
          'id': 2,
          'title': 'Dorigny Loop Ride',
          'type': 'cycle',
          'user_id': 1,
          'is_public': false,
          'duration': 45.0,
          'distance_km': 15.0,
          'created_at': '2026-12-05T16:00:00Z',
        },
        {
          'id': 3,
          'title': 'Bouldering Session',
          'type': 'climbing',
          'user_id': 1,
          'is_public': false,
          'duration': 60.0,
          'distance_km': 0.0,
          'created_at': '2026-12-04T18:00:00Z',
        },
      ]);

      await tester.pumpWidget(const MaterialApp(home: ProfileIndexScreen()));
      await tester.pumpAndSettle();

      final shareTooltip = find.byTooltip('Share profile');
      final settingsTooltip = find.byTooltip('Settings');
      expect(shareTooltip, findsOneWidget);
      expect(settingsTooltip, findsOneWidget);
      expect(
        find.descendant(
          of: shareTooltip,
          matching: find.byIcon(Icons.ios_share),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: settingsTooltip,
          matching: find.byIcon(Icons.settings),
        ),
        findsOneWidget,
      );

      expect(find.byIcon(ActivityCard.getActivityIcon('run')), findsOneWidget);
      expect(
        find.byIcon(ActivityCard.getActivityIcon('cycle')),
        findsOneWidget,
      );
      expect(
        find.byIcon(ActivityCard.getActivityIcon('climbing')),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.filter_hdr), findsNothing);
    },
  );
}
