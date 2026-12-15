import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/screens/app/profile/settings.dart';
import 'package:mobile_app/screens/auth/sign_up.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/widgets/privacy_policy_dialog.dart';

void main() {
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

  testWidgets(
    'PrivacyPolicyDialog matches current app behaviour without encryption claims',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => PrivacyPolicyDialog.show(context),
                child: const Text('Open policy'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open policy'));
      await tester.pumpAndSettle();

      expect(find.byType(PrivacyPolicyDialog), findsOneWidget);

      final allText = tester
          .widgetList<Text>(
            find.descendant(
              of: find.byType(PrivacyPolicyDialog),
              matching: find.byType(Text),
            ),
          )
          .map((widget) => widget.data ?? '')
          .join('\n');

      expect(allText.toLowerCase(), isNot(contains('encrypt')));
      expect(allText, contains('HTTPS (TLS)'));
      expect(allText, contains('2 years'));
      expect(allText, contains('Campus Motion servers'));
      expect(allText, contains('swisstopo'));
      expect(allText, isNot(contains('Esri')));
      expect(allText, contains('privacy@campusmotion.ch'));
      expect(allText, contains('c/o EPFL, 1015 Lausanne, Switzerland'));
      expect(allText, contains('Infomaniak Network SA, Switzerland'));
      expect(allText, contains('at least 18 years old'));
      expect(allText, contains('FDPIC'));
      expect(allText, contains('Objection'));
      expect(allText, contains('Security log'));
      expect(allText, contains('Version ${PrivacyPolicyDialog.version}'));

      await tester.tap(find.text('Dismiss'));
      await tester.pumpAndSettle();
      expect(find.byType(PrivacyPolicyDialog), findsNothing);
    },
  );

  testWidgets('PrivacyPolicyDialog opens from Settings', (tester) async {
    await tester.pumpWidget(host(const ProfileSettingsScreen()));
    await tester.pumpAndSettle();

    final policyTile = find.text('Privacy Policy');
    await tester.ensureVisible(policyTile);
    await tester.tap(policyTile);
    await tester.pumpAndSettle();

    expect(find.byType(PrivacyPolicyDialog), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.byType(PrivacyPolicyDialog), findsNothing);
  });

  testWidgets('PrivacyPolicyDialog opens from Sign-Up', (tester) async {
    await tester.pumpWidget(host(const SignUpScreen()));
    await tester.pumpAndSettle();

    final richTextFinder = find.byWidgetPredicate(
      (widget) =>
          widget is RichText &&
          widget.text.toPlainText().contains('Privacy Policy'),
    );
    expect(richTextFinder, findsOneWidget);

    final richText = tester.widget<RichText>(richTextFinder);
    TapGestureRecognizer? policyRecognizer;
    richText.text.visitChildren((span) {
      if (span is TextSpan && span.text == 'Privacy Policy') {
        policyRecognizer = span.recognizer as TapGestureRecognizer?;
        return false;
      }
      return true;
    });

    expect(policyRecognizer, isNotNull);
    policyRecognizer!.onTap!();
    await tester.pumpAndSettle();

    expect(find.byType(PrivacyPolicyDialog), findsOneWidget);
  });
}
