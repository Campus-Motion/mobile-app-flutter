import 'package:flutter/material.dart';
import 'package:mobile_app/widgets/legal_document_dialog.dart';

/// Displays the Campus Motion privacy policy.
///
/// The text is owned and approved by the project owners. Change [version]
/// whenever the text changes.
class PrivacyPolicyDialog extends StatelessWidget {
  static const String version = '1.0, 15 December 2026';

  static const List<LegalDocumentSection> _sections = [
    LegalDocumentSection(
      title: '1. Who is responsible',
      body:
          'Campus Motion is responsible for your personal data (the controller).\n'
          'Campus Motion, c/o EPFL, 1015 Lausanne, Switzerland\n'
          'privacy@campusmotion.ch\n'
          'This policy follows the Swiss Federal Act on Data Protection (FADP) and, for users in the European Union, the General Data Protection Regulation (GDPR).',
    ),
    LegalDocumentSection(
      title: '2. Minimum age',
      body: 'You must be at least 18 years old to create an account.',
    ),
    LegalDocumentSection(
      title: '3. What we collect, why, and for how long',
      body:
          '• Account data: username, email and password (stored only as a hash). Used to create and secure your account. Legal basis: our contract with you (GDPR Art. 6(1)(b)). Kept until your account is deleted.\n'
          '• Activities and GPS routes: activity type, title, duration and distance, and the routes of imported FIT files (coordinates and timestamps only; the original file and health or sensor fields are discarded). Activities are private by default. When you make an activity public, other signed-in members can see it, including its route. Your routes also build your personal heatmap. Legal basis: contract. Kept until you delete the activity or your account.\n'
          '• Fitness preferences: preferred sports, levels, workout intensity, goals and distance settings. Used to personalise the app. Legal basis: contract. Kept until your account is deleted.\n'
          '• Social data: members you follow and who follow you, events you join, clubs you follow and club proposals you send. Legal basis: contract. Kept until you remove them or delete your account.\n'
          '• Sensitive health data: weight, height and date of birth, only if you explicitly consent (section 4). This data is sent over HTTPS (TLS) to the Campus Motion API. Kept for 2 years from your consent, or less (section 4).\n'
          '• Security log: when you sign in, register, change your password or health data, or are refused access, our server records the action, its time and outcome, your user id and username, your IP address and your app or browser identifier. Used to detect and investigate misuse. Legal basis: our legitimate interest in keeping the service secure (GDPR Art. 6(1)(f)). Kept for 12 months, also after your account is deleted, then erased.\n'
          '• Account deletion: when you delete your account, you are signed out and your profile is hidden at once. Your account and the data above, except the security log, are erased 30 days later.',
    ),
    LegalDocumentSection(
      title: '4. Health data and explicit consent',
      body:
          'Processing of physical health data is based solely on your explicit, opt-in consent (GDPR Art. 9(2)(a), FADP Art. 6(7)). You can grant or revoke this consent at any time on the "Edit Profile" screen. When you revoke consent and save (or choose "Delete Health Data" in Settings), the app requests deletion of your health data from the Campus Motion API. Otherwise your health data is erased 2 years after your consent; updating your metrics does not extend this date.',
    ),
    LegalDocumentSection(
      title: '5. Who receives your data',
      body:
          '• Infomaniak Network SA, Switzerland, hosts the Campus Motion servers, including the Campus Motion API (api.campusmotion.ch).\n'
          '• Map tiles: the Dark and Standard maps are served by Campus Motion servers (tiles.campusmotion.ch). Your GPS routes are never sent to a map provider.\n'
          '• The optional Satellite map loads aerial imagery from the Federal Office of Topography swisstopo, Switzerland, which receives your IP address and the map area displayed.\n'
          '• Links to Strava open on Strava, under Strava\'s own privacy policy.\n'
          'We do not sell your data and use no advertising, analytics or crash-reporting services.',
    ),
    LegalDocumentSection(
      title: '6. Transfers abroad',
      body:
          'Your data is stored and processed in Switzerland. We do not transfer it to other countries.',
    ),
    LegalDocumentSection(
      title: '7. Your rights',
      body:
          '• Access and portability: export your profile, preferences, health data (if stored), activities and social data in JSON format via Settings.\n'
          '• Rectification: correct inaccurate data on your Edit Profile screen.\n'
          '• Erasure: delete your health data or your account in the app.\n'
          '• Restriction and withdrawal of consent: stop the processing of your health data at any time by withdrawing consent.\n'
          '• Objection: object to processing based on our legitimate interest, such as the security log, by writing to privacy@campusmotion.ch.\n'
          '• Complaint: you can complain to the Swiss Federal Data Protection and Information Commissioner (FDPIC, www.edoeb.admin.ch) or, if you live in the European Union, to the data protection authority of your country.',
    ),
    LegalDocumentSection(
      title: '8. Changes and contact',
      body:
          'The version and date at the top of this policy change whenever its text changes. For questions about your data or to exercise your rights, contact us at privacy@campusmotion.ch.',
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
      version: version,
    );
  }
}
