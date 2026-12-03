import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/widgets/app_button.dart';

/// Signs in with offline demo data. Hidden unless
/// [ApiService.isDemoModeAvailable], so release builds never show it.
class DemoModeButton extends StatelessWidget {
  final double? width;
  final String? postAuthRoute;

  /// Overrides the build mode so tests can exercise the release case.
  @visibleForTesting
  final bool debugBuild;

  const DemoModeButton({
    super.key,
    this.width,
    this.postAuthRoute,
    this.debugBuild = kDebugMode,
  });

  @override
  Widget build(BuildContext context) {
    if (!ApiService.isDemoModeAvailable(debugBuild: debugBuild)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: AppButton(
        text: 'Demo Mode (Offline Bypass)',
        variant: AppButtonVariant.secondary,
        icon: Icons.bolt,
        width: width,
        onPressed: () async {
          await AuthService().enterDemoMode();
          if (!context.mounted) return;
          Navigator.pushNamedAndRemoveUntil(
            context,
            postAuthRoute ?? AppRoutes.dashboard,
            (route) => false,
          );
        },
      ),
    );
  }
}
