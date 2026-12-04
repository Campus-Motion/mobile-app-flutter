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
      style: ElevatedButton.styleFrom(
        backgroundColor: isFollowing ? AppColors.divider : AppColors.primary,
        foregroundColor: isFollowing ? AppColors.textPrimary : Colors.white,
        elevation: 0,
        minimumSize: const Size(48, 40),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      child: Text(
        isFollowing ? followingLabel : 'Follow',
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
      ),
    );
  }
}
