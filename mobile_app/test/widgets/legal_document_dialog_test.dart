import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/widgets/legal_document_dialog.dart';
import 'package:mobile_app/widgets/privacy_policy_dialog.dart';
import 'package:mobile_app/widgets/terms_dialog.dart';

void main() {
  Widget dialogHost(void Function(BuildContext) onOpen) {
    return MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () => onOpen(context),
            child: const Text('Open'),
          ),
        ),
      ),
    );
  }

  group('LegalDocumentDialog', () {
    testWidgets('renders title, optional version, sections and closes', (
      tester,
    ) async {
      await tester.pumpWidget(
        dialogHost(
          (context) => LegalDocumentDialog.show(
            context,
            title: 'Community Guidelines',
            version: '2.1',
            sections: const [
              LegalDocumentSection(
                title: '1. Respect',
                body: 'Treat fellow campus runners kindly.',
              ),
            ],
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Community Guidelines'), findsOneWidget);
      expect(find.text('Version 2.1'), findsOneWidget);
      expect(find.text('1. Respect'), findsOneWidget);
      expect(find.text('Treat fellow campus runners kindly.'), findsOneWidget);

      await tester.tap(find.text('Dismiss'));
      await tester.pumpAndSettle();

      expect(find.text('Community Guidelines'), findsNothing);
    });

    testWidgets('close icon button dismisses the dialog', (tester) async {
      await tester.pumpWidget(
        dialogHost(
          (context) => LegalDocumentDialog.show(
            context,
            title: 'Notice',
            sections: const [
              LegalDocumentSection(title: '1. Info', body: 'Details.'),
            ],
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('Notice'), findsOneWidget);

      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Notice'), findsNothing);
    });
  });

  group('TermsDialog', () {
    testWidgets('shows Terms of Service title, version and sections', (
      tester,
    ) async {
      await tester.pumpWidget(dialogHost(TermsDialog.show));

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Terms of Service'), findsOneWidget);
      expect(find.text('Version ${TermsDialog.version}'), findsOneWidget);
      expect(find.text(TermsDialog.sections.first.title), findsOneWidget);
      expect(find.text(TermsDialog.sections.first.body), findsOneWidget);
    });
  });

  group('PrivacyPolicyDialog', () {
    testWidgets('shows Privacy Policy title and sections', (tester) async {
      await tester.pumpWidget(dialogHost(PrivacyPolicyDialog.show));

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Privacy Policy'), findsOneWidget);
      expect(find.text('1. Who is responsible'), findsOneWidget);
      expect(find.text('8. Changes and contact'), findsOneWidget);
    });
  });
}
