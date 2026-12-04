import 'package:flutter/material.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/models/activity_type.dart';
import 'package:mobile_app/models/organization.dart';
import 'package:mobile_app/widgets/app_card.dart';
import 'package:mobile_app/widgets/follow_button.dart';
import 'package:mobile_app/widgets/source_badge.dart';

/// One partner club in a list: logo or initials, name, sports, followers,
/// "via Strava" badge and a follow toggle.
class OrganizationCard extends StatelessWidget {
  const OrganizationCard({
    super.key,
    required this.organization,
    this.onTap,
    this.onFollowToggle,
  });

  final Organization organization;
  final VoidCallback? onTap;

  /// Hidden when null.
  final VoidCallback? onFollowToggle;

  @override
  Widget build(BuildContext context) {
    final followers = organization.followerCount;
    return AppCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      borderRadius: 16,
      border: Border.all(color: AppColors.divider),
      onTap: onTap,
      child: Row(
        children: [
          OrganizationAvatar(organization: organization),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  organization.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  [
                    ...organization.sportTypes
                        .map((t) => ActivityType.fromKey(t).label)
                        .toSet(),
                    '$followers ${followers == 1 ? 'follower' : 'followers'}',
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 6),
                const SourceBadge(),
              ],
            ),
          ),
          if (onFollowToggle != null) ...[
            const SizedBox(width: 8),
            FollowButton(
              isFollowing: organization.isFollowed,
              onPressed: onFollowToggle,
            ),
          ],
        ],
      ),
    );
  }
}

/// A club's logo, or its initials when it has none.
class OrganizationAvatar extends StatelessWidget {
  const OrganizationAvatar({
    super.key,
    required this.organization,
    this.radius = 24,
  });

  final Organization organization;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final logo = organization.logoUrl;
    final initials = organization.name
        .split(' ')
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w[0].toUpperCase())
        .join();
    return CircleAvatar(
      radius: radius,
      backgroundColor: AppColors.primaryLight,
      foregroundImage: logo != null && logo.isNotEmpty
          ? NetworkImage(logo)
          : null,
      onForegroundImageError: logo != null && logo.isNotEmpty
          ? (_, _) {}
          : null,
      child: Text(
        initials,
        style: TextStyle(
          color: AppColors.primary,
          fontWeight: FontWeight.bold,
          fontSize: radius * 0.6,
        ),
      ),
    );
  }
}
