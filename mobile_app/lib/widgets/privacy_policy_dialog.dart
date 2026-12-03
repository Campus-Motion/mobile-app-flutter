import 'package:flutter/material.dart';
import 'package:mobile_app/widgets/legal_document_dialog.dart';

class PrivacyPolicyDialog extends StatelessWidget {
  static const List<LegalDocumentSection> _sections = [
    LegalDocumentSection(
      title: '1. Overview',
      body:
          'Welcome to Campus Motion. We are committed to protecting your personal data and respecting your privacy in compliance with the General Data Protection Regulation (GDPR).',
    ),
    LegalDocumentSection(
      title: '2. Information We Collect',
      body:
          '• Account Information: Username, email, password.\n'
          '• FIT imports: After you confirm, your file is processed temporarily to save a private GPS activity. Only coordinates and timestamps are retained; the original file and health/sensor fields are discarded.\n'
          '• Activities and GPS routes: Existing routes can be used to render your personal heatmap inside Campus Motion. Heatmap generation does not store an extra copy or send your routes to a third-party map provider.\n'
          '• Fitness Preferences: Preferred sports, levels, workout intensity, goals, distance settings.\n'
          '• Sensitive Health Data: Weight, height, age/date of birth (if explicitly consented). This data is encrypted before transmission.',
    ),
    LegalDocumentSection(
      title: '3. Health Data & Explicit Consent',
      body:
          'Processing of physical health data is based solely on your explicit, opt-in consent (GDPR Art. 9). You can grant or revoke this consent at any time via the "Edit Profile" screen. If you revoke consent, your health data will be immediately deleted from our active servers.',
    ),
    LegalDocumentSection(
      title: '4. Storage Limitation',
      body:
          'We only retain your health data as long as necessary. By default, it is retained for a maximum of 2 years (or until a deletion request is made) after which it is automatically purged.',
    ),
    LegalDocumentSection(
      title: '5. Your Rights Under GDPR',
      body:
          '• Right to be Informed: Transparent information about your data processing.\n'
          '• Right of Access & Portability: Download your complete profile, preferences, health data, and activity records in JSON format via settings.\n'
          '• Right to Rectification: Correct inaccurate data on your Edit Profile screen.\n'
          '• Right to Erasure (Right to be Forgotten): Delete your health records or erase your entire account via settings.\n'
          '• Right to Restrict Processing: Halt further processing of your physical data at any time by withdrawing consent.',
    ),
    LegalDocumentSection(
      title: '6. Contact Us',
      body:
          'For questions regarding your privacy rights, please contact our Data Protection Officer at privacy@campusmotion.ch.',
    ),
  ];

  const PrivacyPolicyDialog({super.key});

  static void show(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) => const PrivacyPolicyDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return const LegalDocumentDialog(
      title: 'Privacy Policy',
      sections: _sections,
    );
  }
}
