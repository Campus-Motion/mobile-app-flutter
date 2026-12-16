import 'package:flutter/material.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/services/activity_draft_service.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/error_messages.dart';
import 'package:mobile_app/services/user_service.dart';

/// Asks for confirmation, then requests account deletion, signs out and
/// returns to sign-in. Shared by Settings and Edit Profile.
Future<void> confirmDeleteAccount(BuildContext context) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text(
        'Request account deletion',
        style: TextStyle(color: AppColors.error, fontWeight: FontWeight.bold),
      ),
      content: const Text(
        'This submits an account deletion request to Campus Motion, clears local workout drafts from this device, and signs you out. Your account and data are not erased from our servers immediately.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          style: TextButton.styleFrom(
            backgroundColor: AppColors.error,
            foregroundColor: AppColors.background,
          ),
          child: const Text('Request deletion'),
        ),
      ],
    ),
  );

  if (!context.mounted || confirmed != true) return;
  // Back must not close the loader: the later pop would then close the
  // screen underneath, and Edit Profile would lose its unsaved changes.
  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (context) => const PopScope(
      canPop: false,
      child: Center(child: CircularProgressIndicator(color: AppColors.primary)),
    ),
  );

  try {
    bool localErasureFailed = false;
    try {
      await UserService().deleteMe();
    } on LocalDataErasureException {
      localErasureFailed = true;
    }
    await AuthService().logout();
    // Logout clears the drafts again; warn only if they are still there.
    localErasureFailed =
        localErasureFailed && ActivityDraftService().hasPendingErasure;

    if (!context.mounted) return;
    Navigator.pop(context); // Dismiss loading dialog
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pushNamedAndRemoveUntil(
      context,
      AppRoutes.login,
      (route) => false,
    );
    if (localErasureFailed) {
      messenger.showSnackBar(
        SnackBar(
          content: const Text(
            'Account deletion request submitted, but local workout drafts could not be cleared from this device.',
          ),
          action: SnackBarAction(
            label: 'Retry',
            onPressed: () {
              if (!ApiService().isAuthenticated) {
                ActivityDraftService().retryPendingErasure();
              }
            },
          ),
        ),
      );
    } else {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Account deletion request submitted. Local workout drafts were cleared and you have been signed out.',
          ),
        ),
      );
    }
  } catch (e) {
    if (!context.mounted) return;
    Navigator.pop(context); // Dismiss loading dialog
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          friendlyErrorMessage(e, action: 'Could not request account deletion'),
        ),
      ),
    );
  }
}
