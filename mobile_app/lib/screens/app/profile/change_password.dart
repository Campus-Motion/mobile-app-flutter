import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_app/constants/auth_rules.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/error_messages.dart';
import 'package:mobile_app/widgets/app_button.dart';
import 'package:mobile_app/widgets/master_container.dart';
import 'package:mobile_app/widgets/password_field.dart';

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final AuthService _authService = AuthService();
  final TextEditingController _currentPasswordController =
      TextEditingController();
  final TextEditingController _newPasswordController = TextEditingController();
  final TextEditingController _confirmPasswordController =
      TextEditingController();

  bool _isSubmitting = false;

  bool get _passwordsMismatch =>
      _confirmPasswordController.text.isNotEmpty &&
      _newPasswordController.text != _confirmPasswordController.text;

  bool get _canSubmit =>
      !_isSubmitting &&
      _currentPasswordController.text.isNotEmpty &&
      _newPasswordController.text.isNotEmpty &&
      _confirmPasswordController.text.isNotEmpty &&
      !_passwordsMismatch;

  Future<void> _submit() async {
    if (!_canSubmit) return;

    final ruleError = AuthRules.newPasswordError(_newPasswordController.text);
    if (ruleError != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(ruleError)));
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      await _authService.changePassword(
        _currentPasswordController.text,
        _newPasswordController.text,
      );
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      TextInput.finishAutofillContext();
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      messenger.showSnackBar(
        const SnackBar(content: Text('Password changed successfully.')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      if (ModalRoute.of(context)?.isCurrent != true) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(
              error,
              action: 'Could not change your password',
            ),
          ),
        ),
      );
    }
  }

  @override
  void dispose() {
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MasterContainer(
      padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 20.0),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              icon: const Icon(
                Icons.arrow_back_ios,
                color: AppColors.textPrimary,
              ),
              tooltip: 'Back',
              onPressed: () => Navigator.pop(context),
            ),
            const Expanded(
              child: Text(
                'Change Password',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(width: 48),
          ],
        ),
        const SizedBox(height: 16),
        const Text(
          'Enter your current password and choose a new one.',
          style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 24),
        AutofillGroup(
          onDisposeAction: AutofillContextAction.cancel,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PasswordField(
                controller: _currentPasswordController,
                hintText: 'Current password',
                enabled: !_isSubmitting,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.password],
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 16),
              PasswordField(
                controller: _newPasswordController,
                hintText: 'New password',
                enabled: !_isSubmitting,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.newPassword],
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 16),
              PasswordField(
                controller: _confirmPasswordController,
                hintText: 'Confirm new password',
                enabled: !_isSubmitting,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.newPassword],
                errorText: _passwordsMismatch
                    ? 'Passwords do not match.'
                    : null,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) {
                  if (_canSubmit) _submit();
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        AppButton(
          text: 'Change password',
          isLoading: _isSubmitting,
          onPressed: _canSubmit ? _submit : null,
        ),
      ],
    );
  }
}
