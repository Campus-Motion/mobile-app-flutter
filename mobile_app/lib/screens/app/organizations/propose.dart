import 'package:flutter/material.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/models/organization_proposal.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/error_messages.dart';
import 'package:mobile_app/services/organization_service.dart';
import 'package:mobile_app/widgets/app_button.dart';
import 'package:mobile_app/widgets/labeled_text_field.dart';
import 'package:mobile_app/widgets/master_container.dart';
import 'package:mobile_app/widgets/privacy_policy_dialog.dart';
import 'package:mobile_app/widgets/screen_header.dart';

/// "Propose your club": a club organizer asks us to list their Strava club.
class ProposeOrganizationScreen extends StatefulWidget {
  const ProposeOrganizationScreen({super.key});

  static const int maxDescriptionLength = 500;

  static final RegExp _stravaClubUrl = RegExp(
    r'^https://(www\.)?strava\.com/clubs/[A-Za-z0-9_-]+/?$',
  );
  static final RegExp _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static String? validateRequired(String? value, String field) =>
      (value ?? '').trim().isEmpty ? '$field is required' : null;

  static String? validateStravaUrl(String? value) {
    final url = (value ?? '').trim();
    if (url.isEmpty) return 'Strava club URL is required';
    return _stravaClubUrl.hasMatch(url)
        ? null
        : 'Use the club link, like https://www.strava.com/clubs/123456';
  }

  static String? validateEmail(String? value) {
    final email = (value ?? '').trim();
    if (email.isEmpty) return 'Contact email is required';
    return _email.hasMatch(email) ? null : 'Enter a valid email address';
  }

  @override
  State<ProposeOrganizationScreen> createState() =>
      _ProposeOrganizationScreenState();
}

class _ProposeOrganizationScreenState extends State<ProposeOrganizationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _clubName = TextEditingController();
  final _stravaUrl = TextEditingController();
  final _description = TextEditingController();
  final _contactName = TextEditingController();
  final _contactEmail = TextEditingController(
    text: AuthService().currentUser?.email ?? '',
  );
  bool _isOrganizer = false;
  bool _isSubmitting = false;
  bool _sent = false;

  List<TextEditingController> get _controllers => [
    _clubName,
    _stravaUrl,
    _description,
    _contactName,
    _contactEmail,
  ];

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  String? _clubNameError(String? v) =>
      ProposeOrganizationScreen.validateRequired(v, 'Club name');
  String? _descriptionError(String? v) =>
      ProposeOrganizationScreen.validateRequired(v, 'Description');
  String? _contactNameError(String? v) =>
      ProposeOrganizationScreen.validateRequired(v, 'Contact name');

  /// The Send button stays disabled until every field is valid and the
  /// organizer box is ticked.
  bool get _isValid =>
      _isOrganizer &&
      _clubNameError(_clubName.text) == null &&
      ProposeOrganizationScreen.validateStravaUrl(_stravaUrl.text) == null &&
      _descriptionError(_description.text) == null &&
      _contactNameError(_contactName.text) == null &&
      ProposeOrganizationScreen.validateEmail(_contactEmail.text) == null;

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || !_isValid) return;
    setState(() => _isSubmitting = true);
    try {
      await OrganizationService().submitProposal(
        OrganizationProposal(
          clubName: _clubName.text.trim(),
          stravaUrl: _stravaUrl.text.trim(),
          description: _description.text.trim(),
          contactName: _contactName.text.trim(),
          contactEmail: _contactEmail.text.trim(),
          isOrganizer: _isOrganizer,
        ),
      );
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _sent = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(e, action: 'Could not send your club'),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return MasterContainer(
      padding: EdgeInsets.zero,
      children: [
        const ScreenHeader(title: 'Add your club'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: _sent ? _buildSent() : _buildForm(),
        ),
      ],
    );
  }

  Widget _buildSent() {
    return Column(
      children: [
        const SizedBox(height: 40),
        const Icon(
          Icons.check_circle_outline,
          size: 64,
          color: AppColors.success,
        ),
        const SizedBox(height: 16),
        const Text(
          "Thanks! We'll review your club and get back to you by email.",
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16, color: AppColors.textPrimary),
        ),
        const SizedBox(height: 32),
        AppButton(text: 'Done', onPressed: () => Navigator.pop(context)),
      ],
    );
  }

  Widget _buildForm() {
    return Form(
      key: _formKey,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      onChanged: () => setState(() {}),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Run a sports club on Strava? Send it to us and we will list its '
            'public events in Campus Motion.',
            style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 20),
          LabeledTextField(
            label: 'Club name',
            controller: _clubName,
            validator: _clubNameError,
          ),
          LabeledTextField(
            label: 'Strava club URL',
            controller: _stravaUrl,
            keyboardType: TextInputType.url,
            validator: ProposeOrganizationScreen.validateStravaUrl,
          ),
          LabeledTextField(
            label: 'Short description',
            controller: _description,
            maxLines: 4,
            maxLength: ProposeOrganizationScreen.maxDescriptionLength,
            validator: _descriptionError,
          ),
          LabeledTextField(
            label: 'Contact name',
            controller: _contactName,
            validator: _contactNameError,
          ),
          LabeledTextField(
            label: 'Contact email',
            controller: _contactEmail,
            keyboardType: TextInputType.emailAddress,
            validator: ProposeOrganizationScreen.validateEmail,
          ),
          CheckboxListTile(
            value: _isOrganizer,
            onChanged: (value) => setState(() => _isOrganizer = value ?? false),
            activeColor: AppColors.primary,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text(
              'I am an organizer of this club and agree that its public '
              'events are shown in Campus Motion.',
              style: TextStyle(fontSize: 14, color: AppColors.textPrimary),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                'We use your contact details only to process this request.',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              TextButton(
                onPressed: () => PrivacyPolicyDialog.show(context),
                style: TextButton.styleFrom(foregroundColor: AppColors.primary),
                child: const Text('Privacy policy'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          AppButton(
            text: 'Send',
            isLoading: _isSubmitting,
            onPressed: _isValid ? _submit : null,
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }
}
