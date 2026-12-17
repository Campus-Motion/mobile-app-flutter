import 'package:flutter/material.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/models/activity_type.dart';
import 'package:mobile_app/models/organization.dart';
import 'package:mobile_app/widgets/app_card.dart';
import 'package:mobile_app/widgets/follow_button.dart';
import 'package:mobile_app/widgets/organization_avatar.dart';
import 'package:mobile_app/widgets/source_badge.dart';

/// One partner club in a list: logo or initials, name, sports, followers,
/// "via Strava" badge and an optional follow toggle, extra [badge] or [footer].
class OrganizationCard extends StatelessWidget {
  const OrganizationCard({
    super.key,
    required this.organization,
    this.onTap,
    this.onFollowToggle,
    this.badge,
    this.footer,
  });

  final Organization organization;
  final VoidCallback? onTap;

  /// Hidden when null.
  final VoidCallback? onFollowToggle;

  /// Optional extra chip shown next to [SourceBadge] (e.g. admin status).
  final Widget? badge;

  /// Optional content rendered below the summary row (e.g. admin actions).
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final followers = organization.followerCount;
    return AppCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      borderRadius: 16,
      border: Border.all(color: AppColors.divider),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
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
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [const SourceBadge(), ?badge],
                    ),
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
          if (footer != null) ...[const SizedBox(height: 12), footer!],
        ],
      ),
    );
  }
}
