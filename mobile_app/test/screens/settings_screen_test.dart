import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/screens/app/profile/settings.dart';
import 'package:mobile_app/services/api_service.dart';

void main() {
  // The test font is wider than the real one; scale it down so the existing
  // rows fit and layout overflow is not reported.
  Widget host(Widget home) => MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: const TextScaler.linear(0.6)),
      child: child!,
    ),
    home: home,
  );

  setUp(() {
    ApiService.mockMode = true;
  });

  tearDown(() {
    ApiService.mockMode = false;
  });

  testWidgets('Settings shows no control that does nothing', (tester) async {
    await tester.pumpWidget(host(const ProfileSettingsScreen()));
    await tester.pumpAndSettle();

    expect(find.text('SPORT PREFERENCES'), findsOneWidget);
    expect(find.text('PRIVACY & DATA'), findsOneWidget);
    expect(find.text('ACCOUNT'), findsNothing);
    expect(find.text('Change Email/Password'), findsNothing);
    expect(find.text('Connect Devices'), findsNothing);
  });
}
