import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/widgets/activity_card.dart';
import 'package:mobile_app/widgets/event_date_tile.dart';
import 'package:mobile_app/widgets/event_sport_tile.dart';

Widget _wrap(Widget child, {double textScale = 1}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
    child: Scaffold(body: Center(child: child)),
  ),
);

void main() {
  group('EventSportTile', () {
    testWidgets('shows the sport icon in the sport colour', (tester) async {
      await tester.pumpWidget(_wrap(const EventSportTile(sport: 'running')));

      final icon = tester.widget<Icon>(find.byType(Icon));
      expect(icon.icon, ActivityCard.getActivityIcon('running'));
      expect(icon.color, ActivityCard.getActivityColor('running'));
      expect(icon.icon, isNot(Icons.event));
    });

    testWidgets('falls back to a calendar in terracotta without a sport', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap(const EventSportTile(sport: null)));

      final icon = tester.widget<Icon>(find.byType(Icon));
      expect(icon.icon, Icons.event);
      expect(icon.color, AppColors.primary);
      expect(tester.getSize(find.byType(EventSportTile)), const Size(32, 32));
    });
  });

  group('EventDateTile', () {
    final date = DateTime(2026, 10, 12, 18, 30);

    testWidgets('shows the day over the short weekday', (tester) async {
      await tester.pumpWidget(_wrap(EventDateTile(date: date)));

      expect(find.text('12'), findsOneWidget);
      expect(find.text('MON'), findsOneWidget);
      final day = tester.widget<Text>(find.text('12'));
      expect(day.style?.color, AppColors.onPrimary);
    });

    testWidgets('uses the light tint for relayed events', (tester) async {
      await tester.pumpWidget(_wrap(EventDateTile(date: date, relayed: true)));

      final day = tester.widget<Text>(find.text('12'));
      expect(day.style?.color, AppColors.primaryDark);
    });

    testWidgets('keeps its width and fits at 2x text', (tester) async {
      await tester.pumpWidget(_wrap(EventDateTile(date: date), textScale: 2));

      expect(tester.getSize(find.byType(EventDateTile)).width, 56);
      expect(
        // Painted width, after the tile scaled the text down.
        tester.getBottomRight(find.text('MON')).dx -
            tester.getTopLeft(find.text('MON')).dx,
        lessThanOrEqualTo(56 - 12),
      );
      expect(tester.takeException(), isNull);
    });
  });
}
