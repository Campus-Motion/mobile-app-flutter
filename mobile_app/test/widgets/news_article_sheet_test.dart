import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/news_item.dart';
import 'package:mobile_app/widgets/news_article_sheet.dart';

NewsItem _article({String? photoUrl, String? body}) => NewsItem(
  id: 1,
  title: 'Trail reopens',
  body: body ?? 'The campus trail is open again after maintenance.',
  photoUrl: photoUrl,
  authorId: 7,
  isPublished: true,
  publishedAt: DateTime(2026, 3, 14),
  createdAt: DateTime(2026, 3, 14),
);

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  group('NewsArticleSheet', () {
    testWidgets('renders date, title, untruncated body and close button', (
      tester,
    ) async {
      var closed = false;
      await tester.pumpWidget(
        _wrap(NewsArticleSheet(item: _article(), onClose: () => closed = true)),
      );

      expect(find.text('Mar 14, 2026'), findsOneWidget);
      expect(find.text('Trail reopens'), findsOneWidget);

      final bodyText = tester.widget<Text>(
        find.text('The campus trail is open again after maintenance.'),
      );
      expect(bodyText.maxLines, isNull);
      expect(bodyText.overflow, isNull);

      final closeButton = find.byTooltip('Close');
      expect(closeButton, findsOneWidget);
      await tester.tap(closeButton);
      expect(closed, isTrue);
    });

    testWidgets('omits cover image when there is no photo', (tester) async {
      await tester.pumpWidget(
        _wrap(NewsArticleSheet(item: _article(), onClose: () {})),
      );

      expect(find.byType(Image), findsNothing);
      expect(find.byIcon(Icons.broken_image), findsNothing);
    });

    testWidgets('shows broken-image fallback when the photo fails to load', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          NewsArticleSheet(
            item: _article(photoUrl: '/uploads/missing.jpg'),
            onClose: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.broken_image), findsOneWidget);
    });

    testWidgets('scrolls long body cleanly on a narrow screen', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final longBody = List.generate(
        25,
        (i) => 'Paragraph ${i + 1}: Campus trail safety update for runners.',
      ).join('\n\n');

      await tester.pumpWidget(
        _wrap(
          NewsArticleSheet(
            item: _article(body: longBody),
            onClose: () {},
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.byType(SingleChildScrollView), findsOneWidget);
      expect(find.byTooltip('Close'), findsOneWidget);
    });
  });
}
