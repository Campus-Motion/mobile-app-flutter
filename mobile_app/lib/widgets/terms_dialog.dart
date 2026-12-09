import 'package:flutter/material.dart';
import 'package:mobile_app/widgets/legal_document_dialog.dart';

/// Displays the Campus Motion Terms of Service and holds the active version string.
///
/// The final legal text and [version] are owned and approved by the project owners.
class TermsDialog extends StatelessWidget {
  /// Version identifier recorded with the user's acceptance at sign-up.
  static const String version = '1.0';

  /// Placeholder Terms of Service sections supplied as constants until the
  /// project owners provide the final approved text.
  static const List<LegalDocumentSection> sections = [
    LegalDocumentSection(
      title: '1. Scope',
      body:
          'These Terms of Service govern your use of Campus Motion, the sports and health community application for the EPFL and UNIL campuses. By creating an account, you agree to these terms.',
    ),
    LegalDocumentSection(
      title: '2. Accounts',
      body:
          'You are responsible for providing accurate registration details, keeping your login credentials confidential, and all activity performed under your account.',
    ),
    LegalDocumentSection(
      title: '3. Community Conduct',
      body:
          'Use events, activities and social features respectfully. Do not submit unlawful, abusive, harassing or misleading content, or attempt to disrupt the service.',
    ),
    LegalDocumentSection(
      title: '4. Health and Safety',
      body:
          'You participate in physical activities, trails and campus events at your own responsibility. Campus Motion does not provide medical advice.',
    ),
    LegalDocumentSection(
      title: '5. Privacy and Your Data',
      body:
          'Personal data and optional health data are handled as described in the Privacy Policy. Health data requires explicit opt-in consent and can be exported or deleted from Settings.',
    ),
    LegalDocumentSection(
      title: '6. Changes and Contact',
      body:
          'Campus Motion may update these Terms of Service when the service evolves. For questions regarding these terms, contact the Campus Motion project maintainers.',
    ),
  ];

  const TermsDialog({super.key});

  static void show(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) => const TermsDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return const LegalDocumentDialog(
      title: 'Terms of Service',
      version: version,
      sections: sections,
    );
  }
}
