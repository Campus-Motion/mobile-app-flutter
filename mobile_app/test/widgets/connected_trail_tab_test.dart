import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/widgets/connected_trail_tab.dart';
import 'package:mobile_app/widgets/empty_state.dart';

void main() {
  testWidgets('ConnectedTrailTab renders coming soon EmptyState', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: ConnectedTrailTab())),
    );

    expect(find.byType(EmptyState), findsOneWidget);
    expect(find.text('Connected trail coming soon'), findsOneWidget);
    expect(
      find.text('The connected campus trail is not available yet.'),
      findsOneWidget,
    );
  });
}
