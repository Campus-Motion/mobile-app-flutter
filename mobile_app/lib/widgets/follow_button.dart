import 'package:flutter/material.dart';
import 'package:mobile_app/constants/colors.dart';

/// Compact Follow / Following toggle for members and clubs.
class FollowButton extends StatelessWidget {
  const FollowButton({
    super.key,
    required this.isFollowing,
    required this.onPressed,
    this.followingLabel = 'Following',
    this.isPending = false,
    this.pendingSemanticsLabel,
  });

  final bool isFollowing;
  final VoidCallback? onPressed;

  /// Label while following ("Following" for clubs, "Unfollow" for members).
  final String followingLabel;

  /// Shows a spinner and ignores taps while the request runs.
  final bool isPending;

  /// Screen reader label of the spinner, such as "Following alice".
  final String? pendingSemanticsLabel;

  @override
  Widget build(BuildContext context) {
    final backgroundColor = isFollowing
        ? AppColors.surfaceLight
        : AppColors.primaryDark;
    final foregroundColor = isFollowing
        ? AppColors.textPrimary
        : AppColors.background;

    // Swallows taps while pending so they don't reach the row behind.
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: isPending ? () {} : null,
      child: ElevatedButton(
        onPressed: isPending ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: backgroundColor,
          foregroundColor: foregroundColor,
          disabledBackgroundColor: backgroundColor.withValues(alpha: 0.6),
          disabledForegroundColor: foregroundColor,
          elevation: 0,
          minimumSize: const Size(84, 40),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        ),
        child: isPending
            ? SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: foregroundColor,
                  semanticsLabel: pendingSemanticsLabel,
                ),
              )
            : Text(
                isFollowing ? followingLabel : 'Follow',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
      ),
    );
  }
}
