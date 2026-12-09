import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/widgets/master_container.dart';
import 'package:mobile_app/screens/auth/demo_mode_button.dart';

class WelcomeScreen extends StatelessWidget {
  /// Overrides the build mode so tests can exercise the release case.
  @visibleForTesting
  final bool debugBuild;

  const WelcomeScreen({super.key, this.debugBuild = kDebugMode});

  @override
  Widget build(BuildContext context) {
    return MasterContainer(
      padding: const EdgeInsets.symmetric(horizontal: 40.0, vertical: 20.0),
      scrollable: false,
      children: [
        const SizedBox(height: 16),
        const Image(image: AssetImage('assets/images/logo_peach.png')),
        const Spacer(flex: 1),
        TextButton(
          onPressed: () => Navigator.pushNamed(context, AppRoutes.signup),
          style: TextButton.styleFrom(
            minimumSize: const Size(300, 50),
            backgroundColor: AppColors.primaryDark,
            foregroundColor: AppColors.background,
          ),
          child: const Text('Sign Up'),
        ),
        const SizedBox(height: 16),
        OutlinedButton(
          onPressed: () => Navigator.pushNamed(context, AppRoutes.signin),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(300, 50),
            backgroundColor: AppColors.background,
            foregroundColor: AppColors.primaryDark,
            side: const BorderSide(color: AppColors.primaryDark),
          ),
          child: const Text('Sign In'),
        ),
        DemoModeButton(width: 300, debugBuild: debugBuild),
        const SizedBox(height: 24),
      ],
    );
  }
}
