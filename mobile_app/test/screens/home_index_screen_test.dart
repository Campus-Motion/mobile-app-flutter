import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/screens/app/home/index.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/widgets/master_container.dart';
import 'package:mobile_app/widgets/news_article_sheet.dart';
import 'package:mobile_app/widgets/news_card.dart';

void main() {
  setUp(() {
    ApiService.mockMode = true;
  });

  tearDown(() {
    ApiService.mockMode = false;
  });

  testWidgets(
    'HomeIndexScreen loads upcoming events and excludes past events after refresh',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: const HomeIndexScreen(),
          onGenerateRoute: AppRoutes.generateRoute,
        ),
      );

      await tester.pumpAndSettle();

      // Check that upcoming event is visible and past event is excluded on initial load
      expect(find.text('Sunset Lake Trail Run'), findsOneWidget);
      expect(find.text('Past Campus Welcome Run'), findsNothing);

      // Trigger pull-to-refresh
      final refreshIndicator = tester.widget<RefreshIndicator>(
        find.byType(RefreshIndicator),
      );
      await refreshIndicator.onRefresh();
      await tester.pumpAndSettle();

      // Check that after pull-to-refresh, past event is still excluded and upcoming event is shown
      expect(find.text('Sunset Lake Trail Run'), findsOneWidget);
      expect(find.text('Past Campus Welcome Run'), findsNothing);
    },
  );

  testWidgets(
    'HomeIndexScreen truncates news cards and opens full article bottom sheet on tap',
    (tester) async {
      tester.view.physicalSize = const Size(1400, 2000);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: const HomeIndexScreen(),
          onGenerateRoute: AppRoutes.generateRoute,
        ),
      );
      await tester.pumpAndSettle();

      final cards = tester.widgetList<NewsCard>(find.byType(NewsCard)).toList();
      expect(cards, isNotEmpty);
      for (final card in cards) {
        expect(card.maxBodyLines, 4);
        expect(card.onTap, isNotNull);
      }
      expect(find.text('Read more'), findsNWidgets(cards.length));

      // Tap the first news card to open the full article modal bottom sheet.
      await tester.ensureVisible(find.byType(NewsCard).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(NewsCard).first);
      await tester.pumpAndSettle();

      expect(find.byType(NewsArticleSheet), findsOneWidget);
      expect(find.byTooltip('Close'), findsOneWidget);

      // Verify the sheet is constrained to the 450 px column width on wide screens.
      final sheetSize = tester.getSize(find.byType(NewsArticleSheet));
      expect(sheetSize.width, lessThanOrEqualTo(MasterContainer.maxWidth));

      // Verify full body inside the sheet has no line cap.
      final sheetBody = tester.widget<Text>(
        find.descendant(
          of: find.byType(NewsArticleSheet),
          matching: find.text(cards.first.item.body),
        ),
      );
      expect(sheetBody.maxLines, isNull);
      expect(sheetBody.overflow, isNull);

      // Close via the Close button and verify clean return to Home.
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(NewsArticleSheet), findsNothing);
      expect(find.text('Latest News'), findsOneWidget);

      // Reopen and dismiss via tapping outside (barrier) to verify clean return.
      await tester.tap(find.byType(NewsCard).first);
      await tester.pumpAndSettle();
      expect(find.byType(NewsArticleSheet), findsOneWidget);

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.byType(NewsArticleSheet), findsNothing);
      expect(find.text('Latest News'), findsOneWidget);
    },
  );
}
