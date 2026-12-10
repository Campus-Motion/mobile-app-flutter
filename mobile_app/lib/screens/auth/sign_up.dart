import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/constants/auth_rules.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/widgets/app_button.dart';
import 'package:mobile_app/widgets/master_container.dart';
import 'package:mobile_app/widgets/password_field.dart';
import 'package:mobile_app/widgets/privacy_policy_dialog.dart';
import 'package:mobile_app/widgets/terms_dialog.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/error_messages.dart';

class SignUpScreen extends StatefulWidget {
  final String? postAuthRoute;

  const SignUpScreen({super.key, this.postAuthRoute});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmPasswordController =
      TextEditingController();

  bool _acceptedTerms = false;
  bool _isSubmitting = false;

  late final TapGestureRecognizer _termsRecognizer;
  late final TapGestureRecognizer _privacyRecognizer;

  @override
  void initState() {
    super.initState();
    _termsRecognizer = TapGestureRecognizer()
      ..onTap = () => TermsDialog.show(context);
    _privacyRecognizer = TapGestureRecognizer()
      ..onTap = () => PrivacyPolicyDialog.show(context);
  }

  Future<void> _handleSignUp() async {
    if (!_acceptedTerms) return;

    final username = _usernameController.text;
    // The email is trimmed; the password is sent exactly as typed.
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final confirmPassword = _confirmPasswordController.text;

    if (username.isEmpty ||
        email.isEmpty ||
        password.isEmpty ||
        confirmPassword.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please fill in all fields.")),
      );
      return;
    }

    final ruleError =
        AuthRules.usernameError(username) ??
        AuthRules.emailError(email) ??
        AuthRules.newPasswordError(password);
    if (ruleError != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(ruleError)));
      return;
    }

    if (password != confirmPassword) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text("Passwords do not match.")));
      return;
    }

    setState(() {
      _isSubmitting = true;
    });

    try {
      await AuthService().register(
        username,
        email,
        password,
        termsAcceptedAt: DateTime.now().toUtc(),
        termsVersion: TermsDialog.version,
      );
      // Auto-login after successful registration
      await AuthService().login(email, password);
      if (!mounted) return;
      TextInput.finishAutofillContext();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Welcome to Campus Motion!')),
      );
      Navigator.pushNamedAndRemoveUntil(
        context,
        widget.postAuthRoute ?? AppRoutes.dashboard,
        (route) => false,
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(
              error,
              action: 'Could not create your account',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _termsRecognizer.dispose();
    _privacyRecognizer.dispose();
    _usernameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  InputDecoration _customInputDecoration(String hint, IconData icon) {
    return InputDecoration(
      hintText: hint,
      counterText: '',
      prefixIcon: Icon(icon, color: AppColors.textSecondary),
      filled: true,
      fillColor: AppColors.surfaceLight,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12.0),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12.0),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    );
  }

  @override
  Widget build(BuildContext context) {
    const legalLinkStyle = TextStyle(
      color: AppColors.primaryDark,
      fontWeight: FontWeight.bold,
      decoration: TextDecoration.underline,
      decorationColor: AppColors.primaryDark,
    );

    return MasterContainer(
      padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 40.0),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: IconButton(
            icon: const Icon(Icons.arrow_back_ios, color: Colors.black87),
            onPressed: () => Navigator.pop(context),
          ),
        ),
        const SizedBox(height: 10),
        const Image(
          image: AssetImage('assets/images/logo_peach.png'),
          height: 80,
        ),
        const SizedBox(height: 40),

        const Text(
          'Create Account',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Join Campus Motion today',
          style: TextStyle(fontSize: 16, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 40),

        AutofillGroup(
          // Save credentials only after success (finishAutofillContext), not
          // when the user leaves after a failed attempt.
          onDisposeAction: AutofillContextAction.cancel,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _usernameController,
                enabled: !_isSubmitting,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.newUsername],
                autocorrect: false,
                enableSuggestions: false,
                maxLength: AuthRules.usernameMaxLength,
                inputFormatters: AuthRules.usernameInputFormatters,
                decoration: _customInputDecoration(
                  'Username',
                  Icons.person_outline,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _emailController,
                enabled: !_isSubmitting,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email],
                autocorrect: false,
                enableSuggestions: false,
                maxLength: AuthRules.emailMaxLength,
                inputFormatters: AuthRules.emailInputFormatters,
                decoration: _customInputDecoration(
                  'Email',
                  Icons.email_outlined,
                ),
              ),
              const SizedBox(height: 16),
              PasswordField(
                controller: _passwordController,
                enabled: !_isSubmitting,
                hintText: 'Password',
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.newPassword],
              ),
              const SizedBox(height: 16),
              PasswordField(
                controller: _confirmPasswordController,
                enabled: !_isSubmitting,
                hintText: 'Confirm Password',
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.newPassword],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Checkbox(
              value: _acceptedTerms,
              activeColor: AppColors.primaryDark,
              semanticLabel: 'Accept Terms of Service and Privacy Policy',
              onChanged: _isSubmitting
                  ? null
                  : (value) {
                      setState(() {
                        _acceptedTerms = value ?? false;
                      });
                    },
            ),
            Expanded(
              child: Text.rich(
                TextSpan(
                  text: 'I accept the ',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                    height: 1.4,
                  ),
                  children: [
                    TextSpan(
                      text: 'Terms of Service',
                      style: legalLinkStyle,
                      recognizer: _termsRecognizer,
                    ),
                    const TextSpan(text: ' and the '),
                    TextSpan(
                      text: 'Privacy Policy',
                      style: legalLinkStyle,
                      recognizer: _privacyRecognizer,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        AppButton(
          text: 'Create Account',
          height: 54,
          isLoading: _isSubmitting,
          onPressed: _acceptedTerms ? _handleSignUp : null,
        ),

        const SizedBox(height: 32),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              "Already have an account? ",
              style: TextStyle(color: AppColors.textSecondary, fontSize: 15),
            ),
            GestureDetector(
              onTap: () => Navigator.pop(context),
              child: const Text(
                "Log in",
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primaryDark,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
