import 'package:flutter/material.dart';
import 'package:mobile_app/constants/colors.dart';

/// Compact Follow / Following toggle for members and clubs.
class FollowButton extends StatelessWidget {
  const FollowButton({
    super.key,
    required this.isFollowing,
    required this.onPressed,
    this.followingLabel = 'Following',
  });

  final bool isFollowing;
  final VoidCallback? onPressed;

  /// Label while following ("Following" for clubs, "Unfollow" for members).
  final String followingLabel;

  @override
  Widget build(BuildContext context) {
    return ElevatedButton(
      onPressed: onPressed,
      // Dark text on both states: white on primary is only 3.1:1.
      style: ElevatedButton.styleFrom(
        backgroundColor: isFollowing
            ? AppColors.divider
            : AppColors.primaryLight,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        minimumSize: const Size(48, 40),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: isFollowing
              ? BorderSide.none
              : const BorderSide(color: AppColors.primary, width: 1.5),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      child: Text(
        isFollowing ? followingLabel : 'Follow',
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
      ),
    );
  }
}
