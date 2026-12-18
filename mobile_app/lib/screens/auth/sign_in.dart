import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/constants/auth_rules.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/widgets/master_container.dart';
import 'package:mobile_app/screens/auth/demo_mode_button.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/error_messages.dart';
import 'package:mobile_app/widgets/password_field.dart';

class SignInScreen extends StatefulWidget {
  final String? postAuthRoute;

  /// Overrides the build mode so tests can exercise the release case.
  @visibleForTesting
  final bool debugBuild;

  const SignInScreen({
    super.key,
    this.postAuthRoute,
    this.debugBuild = kDebugMode,
  });

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  // Failed sign-ins in a row and the timer that re-enables Sign In.
  int _failedAttempts = 0;
  Timer? _cooldownTimer;

  /// Disables Sign In for 2 seconds after a failure, doubling after each
  /// further failure up to 30 seconds.
  void _startCooldown() {
    _failedAttempts++;
    final seconds = min(2 << min(_failedAttempts - 1, 4), 30);
    _cooldownTimer?.cancel();
    setState(() {
      _cooldownTimer = Timer(Duration(seconds: seconds), () {
        if (mounted) setState(() => _cooldownTimer = null);
      });
    });
  }

  Future<void> _handleEmailLogin() async {
    // Trimmed so a stray space does not make a different email; the password
    // is sent exactly as typed. Only presence and the maximums are checked,
    // because older accounts may not follow the sign-up rules.
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (email.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please fill in all fields.")),
      );
      return;
    }

    // Show loading indicator. Back cannot close it: the fields must stay as
    // submitted, and the pops below expect the dialog to be on top.
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const PopScope(
        canPop: false,
        child: Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      ),
    );

    try {
      await AuthService().login(email, password);
      if (mounted) {
        TextInput.finishAutofillContext();
        Navigator.pop(context); // Dismiss loading dialog
        Navigator.pushNamedAndRemoveUntil(
          context,
          widget.postAuthRoute ?? AppRoutes.dashboard,
          (route) => false,
        );
      }
    } catch (error) {
      if (mounted) {
        Navigator.pop(context); // Dismiss loading dialog
        _startCooldown();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(error, action: 'Could not sign in'),
            ),
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _cooldownTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MasterContainer(
      children: [
        const SizedBox(height: 20),
        const Image(
          image: AssetImage('assets/images/logo_peach.png'),
          height: 100,
        ),
        const SizedBox(height: 50),

        const Text(
          'Welcome back',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Sign in to continue to Campus Motion',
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
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email],
                autocorrect: false,
                enableSuggestions: false,
                maxLength: AuthRules.emailMaxLength,
                inputFormatters: AuthRules.emailInputFormatters,
                decoration: InputDecoration(
                  hintText: 'Email',
                  counterText: '',
                  prefixIcon: const Icon(
                    Icons.email_outlined,
                    color: AppColors.textSecondary,
                  ),
                  filled: true,
                  fillColor: AppColors.surfaceLight,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12.0),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12.0),
                    borderSide: const BorderSide(
                      color: AppColors.primary,
                      width: 1.5,
                    ),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 16,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              PasswordField(
                controller: _passwordController,
                hintText: 'Password',
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.password],
                onSubmitted: (_) {
                  if (_cooldownTimer == null) _handleEmailLogin();
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 32),

        ElevatedButton(
          onPressed: _cooldownTimer == null ? _handleEmailLogin : null,
          style: ElevatedButton.styleFrom(
            minimumSize: const Size(double.infinity, 54),
            elevation: 0,
            backgroundColor: AppColors.primaryDark,
            foregroundColor: AppColors.background,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12.0),
            ),
          ),
          child: Text(
            _cooldownTimer == null ? 'Sign In' : 'Please wait...',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
        ),
        DemoModeButton(
          postAuthRoute: widget.postAuthRoute,
          debugBuild: widget.debugBuild,
        ),
        const SizedBox(height: 32),

        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              "Don't have an account? ",
              style: TextStyle(color: AppColors.textSecondary, fontSize: 15),
            ),
            GestureDetector(
              onTap: () => Navigator.pushNamed(
                context,
                AppRoutes.signup,
                arguments: widget.postAuthRoute,
              ),
              child: const Text(
                "Sign up",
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
