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
          '• FIT imports: When you import a FIT file, it is processed to save a private GPS activity by default. Only coordinates and timestamps are retained; the original file and health/sensor fields are discarded.\n'
          '• Activities and GPS routes: Logged and recorded activities are private by default until you choose to make them public. Your routes can be used to display your personal heatmap inside Campus Motion without storing an extra copy or sending your GPS tracks to a third-party map provider. Default background map tiles (Dark and Standard, Switzerland and Alps coverage) are served directly by Campus Motion servers; the optional Satellite view (Switzerland coverage) loads aerial imagery from the Federal Office of Topography (swisstopo).\n'
          '• Fitness Preferences: Preferred sports, levels, workout intensity, goals, distance settings.\n'
          '• Sensitive Health Data: Weight, height, and date of birth (only if you explicitly consent). It is encrypted on your device with a key that only your password unlocks, then sent over HTTPS (TLS) to the Campus Motion API, which stores only the encrypted form. If you lose your password, this data cannot be recovered.',
    ),
    LegalDocumentSection(
      title: '3. Health Data & Explicit Consent',
      body:
          'Processing of physical health data is based solely on your explicit, opt-in consent (GDPR Art. 9). You can grant or revoke this consent at any time on the "Edit Profile" screen. When you revoke consent and save (or choose "Delete Health Data" in Settings), the app requests deletion of your health data from the Campus Motion API.',
    ),
    LegalDocumentSection(
      title: '4. Storage Limitation',
      body:
          'We only retain your health data as long as necessary. When you consent to storing health data, the app sets a retention date of 2 years from your consent (kept unchanged when you update your metrics), unless you withdraw consent or request deletion earlier.',
    ),
    LegalDocumentSection(
      title: '5. Your Rights Under GDPR',
      body:
          '• Right to be Informed: Transparent information about your data processing.\n'
          '• Right of Access & Portability: Export your profile, preferences, health data (if stored), and activity records in JSON format via Settings.\n'
          '• Right to Rectification: Correct inaccurate data on your Edit Profile screen.\n'
          '• Right to Erasure (Right to be Forgotten): Request deletion of your health data or your account via Settings.\n'
          '• Right to Restrict Processing: Halt further processing of your physical data at any time by withdrawing consent.',
    ),
    LegalDocumentSection(
      title: '6. Contact Us',
      body:
          'For questions regarding your privacy rights, please contact us at privacy@campusmotion.ch.',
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
