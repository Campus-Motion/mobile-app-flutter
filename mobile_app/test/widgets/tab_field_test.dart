import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/widgets/tab_field.dart';

void main() {
  Widget host(Widget child, {EdgeInsets padding = EdgeInsets.zero}) =>
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(padding: padding),
          child: Scaffold(body: Column(children: [child])),
        ),
      );

  testWidgets('TabField draws a terracotta field with white content', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        const TabField(
          leading: Text('Logo'),
          title: 'Activity Hub',
          child: Text('Figures'),
        ),
      ),
    );

    // The terracotta ground and track lanes are painted behind the content.
    expect(
      find.descendant(
        of: find.byType(TabField),
        matching: find.byType(CustomPaint),
      ),
      findsWidgets,
    );
    expect(find.text('Logo'), findsOneWidget);
    expect(find.text('Figures'), findsOneWidget);
    final title = tester.widget<Text>(find.text('Activity Hub'));
    expect(title.style?.color, Colors.white);
    expect(title.style?.fontStyle, FontStyle.italic);

    final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
      find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
    );
    expect(region.value, SystemUiOverlayStyle.light);
  });

  testWidgets('TabField pads below the status bar and keeps a bottom flush', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        const TabField(bottom: SizedBox(key: Key('bar'), height: 40)),
        padding: const EdgeInsets.only(top: 30),
      ),
    );

    // No title: status bar inset plus the compact 8 px top padding.
    expect(tester.getTopLeft(find.byKey(const Key('bar'))).dy, 38);
    // The bottom sits flush with the field's lower edge.
    expect(
      tester.getBottomLeft(find.byKey(const Key('bar'))).dy,
      tester.getBottomLeft(find.byType(TabField)).dy,
    );
    expect(find.byType(Text), findsNothing);
  });
}
