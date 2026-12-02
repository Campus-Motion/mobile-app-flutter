import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/screens/auth/sign_in.dart';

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

  testWidgets('SignInScreen shows no control that does nothing', (
    tester,
  ) async {
    await tester.pumpWidget(host(const SignInScreen()));

    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Sign In'), findsOneWidget);
    expect(find.text('Continue with Google'), findsNothing);
    expect(find.text('OR'), findsNothing);
    expect(find.text('Forgot Password?'), findsNothing);
  });
}
