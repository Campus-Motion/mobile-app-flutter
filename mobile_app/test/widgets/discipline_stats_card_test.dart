import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/widgets/app_card.dart';
import 'package:mobile_app/widgets/discipline_stats_card.dart';

void main() {
  group('DisciplineStatsCard widget tests', () {
    testWidgets(
      'renders separate Total and Best cards with external titles, min units and elevation info menu',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: DisciplineStatsCard(
                activityCount: 5,
                totalDistanceKm: 32.4,
                totalDurationMinutes: 185.0,
                elevationGainLoss: (420, 410),
                showElevation: true,
                accentColor: AppColors.activityRun,
                analyzedCount: 5,
                longestDistanceKm: 12.5,
                longestDurationMinutes: 35.0,
                biggestAbsoluteElevationM: 430,
              ),
            ),
          ),
        );

        expect(find.byType(AppCard), findsNWidgets(2));
        expect(find.text('Total'), findsOneWidget);
        expect(find.text('Best'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(AppCard),
            matching: find.text('Total'),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: find.byType(AppCard),
            matching: find.text('Best'),
          ),
          findsNothing,
        );

        expect(find.text('Activities'), findsOneWidget);
        expect(find.text('5'), findsOneWidget);
        expect(find.text('Total distance'), findsOneWidget);
        expect(find.text('32.4'), findsOneWidget);
        expect(find.text('Total time'), findsOneWidget);
        expect(find.text('3h 05'), findsOneWidget);
        expect(find.text('Total elevation'), findsOneWidget);
        expect(find.text('+420 / -410'), findsOneWidget);

        expect(find.text('Longest distance'), findsOneWidget);
        expect(find.text('12.5'), findsOneWidget);
        expect(find.text('Longest duration'), findsOneWidget);
        expect(find.text('35'), findsOneWidget);
        expect(find.text('Best elevation'), findsOneWidget);
        expect(find.text('430'), findsOneWidget);
        expect(find.text('km'), findsNWidgets(2));
        expect(find.text('min'), findsNWidgets(2));
        expect(find.text('m'), findsNWidgets(2));
        expect(find.textContaining('GPS (.fit) data'), findsNothing);

        await tester.tap(find.byIcon(Icons.info_outline));
        await tester.pumpAndSettle();

        expect(
          find.text(DisciplineStatsCard.bestElevationInfoText),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'hides Total elevation and Best elevation when showElevation is false (swimming)',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: DisciplineStatsCard(
                activityCount: 3,
                totalDistanceKm: 4.5,
                totalDurationMinutes: 95.0,
                elevationGainLoss: (10, 10),
                showElevation: false,
                accentColor: AppColors.activitySwim,
                longestDistanceKm: 2.0,
                longestDurationMinutes: 40.0,
                biggestAbsoluteElevationM: 20,
              ),
            ),
          ),
        );

        expect(find.byType(AppCard), findsNWidgets(2));
        expect(find.text('Total'), findsOneWidget);
        expect(find.text('Activities'), findsOneWidget);
        expect(find.text('3'), findsOneWidget);
        expect(find.text('Total distance'), findsOneWidget);
        expect(find.text('4.5'), findsOneWidget);
        expect(find.text('Total time'), findsOneWidget);
        expect(find.text('1h 35'), findsOneWidget);
        expect(find.text('Total elevation'), findsNothing);

        expect(find.text('Best'), findsOneWidget);
        expect(find.text('Longest distance'), findsOneWidget);
        expect(find.text('2.0'), findsOneWidget);
        expect(find.text('Longest duration'), findsOneWidget);
        expect(find.text('40'), findsOneWidget);
        expect(find.text('min'), findsNWidgets(2));
        expect(find.text('Best elevation'), findsNothing);
        expect(find.byIcon(Icons.info_outline), findsNothing);
      },
    );

    testWidgets(
      'shows GPS (.fit) coverage note and placeholders when values are missing and survives 320px width',
      (tester) async {
        tester.view.physicalSize = const Size(320, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: DisciplineStatsCard(
                activityCount: 4,
                totalDistanceKm: 18.0,
                totalDurationMinutes: 110.0,
                elevationGainLoss: null,
                showElevation: true,
                analyzedCount: 2,
              ),
            ),
          ),
        );

        expect(find.text('Total'), findsOneWidget);
        expect(find.text('Best'), findsOneWidget);
        expect(find.text('4'), findsOneWidget);
        expect(find.text('--'), findsNWidgets(4));
        expect(
          find.text('2 of 4 activities include GPS (.fit) data.'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'shows only activity count when showCountOnly is true (Other)',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: DisciplineStatsCard(
                activityCount: 7,
                totalDistanceKm: 12.0,
                totalDurationMinutes: 60.0,
                elevationGainLoss: (100, 100),
                showCountOnly: true,
                accentColor: AppColors.activityDefault,
                analyzedCount: 0,
                longestDistanceKm: 6.0,
                longestDurationMinutes: 30.0,
                biggestAbsoluteElevationM: 100,
              ),
            ),
          ),
        );

        expect(find.byType(AppCard), findsOneWidget);
        expect(find.text('Activities'), findsOneWidget);
        expect(find.text('7'), findsOneWidget);
        expect(find.text('Total'), findsNothing);
        expect(find.text('Best'), findsNothing);
        expect(find.text('Total distance'), findsNothing);
        expect(find.text('Total time'), findsNothing);
        expect(find.text('Total elevation'), findsNothing);
        expect(find.text('Longest distance'), findsNothing);
        expect(find.text('Longest duration'), findsNothing);
        expect(find.text('Best elevation'), findsNothing);
        expect(find.textContaining('GPS (.fit) data'), findsNothing);
      },
    );

    testWidgets('survives 320px width with populated Total and Best cards', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: DisciplineStatsCard(
              activityCount: 12,
              totalDistanceKm: 142.5,
              totalDurationMinutes: 810.0,
              elevationGainLoss: (3200, 3150),
              showElevation: true,
              accentColor: AppColors.activityRun,
              longestDistanceKm: 21.1,
              longestDurationMinutes: 115.0,
              biggestAbsoluteElevationM: 1280,
            ),
          ),
        ),
      );

      expect(find.text('Total'), findsOneWidget);
      expect(find.text('Best'), findsOneWidget);
      expect(find.text('Longest distance'), findsOneWidget);
      expect(find.text('21.1'), findsOneWidget);
      expect(find.text('Longest duration'), findsOneWidget);
      expect(find.text('1h 55'), findsOneWidget);
      expect(find.text('Best elevation'), findsOneWidget);
      expect(find.text('1280'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
