import 'package:flutter/material.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/widgets/app_card.dart';
import 'package:mobile_app/widgets/master_container.dart';
import 'package:mobile_app/widgets/screen_header.dart';

/// Entry point of the admin tools. Only admins reach it: [AppRoutes] shows
/// "Not authorized" to everyone else, and the backend answers 403.
class AdminIndexScreen extends StatelessWidget {
  const AdminIndexScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return MasterContainer(
      padding: EdgeInsets.zero,
      children: [
        const ScreenHeader(title: 'Admin'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            children: [
              _AdminHubTile(
                icon: Icons.inbox_outlined,
                title: 'Club proposals',
                subtitle: 'Review, approve or reject submitted Strava clubs',
                onTap: () =>
                    Navigator.pushNamed(context, AppRoutes.adminProposals),
              ),
              const SizedBox(height: 16),
              _AdminHubTile(
                icon: Icons.groups_outlined,
                title: 'Partner clubs',
                subtitle: 'Edit clubs, sports and pause or resume the relay',
                onTap: () =>
                    Navigator.pushNamed(context, AppRoutes.adminOrganizations),
              ),
              const SizedBox(height: 16),
              _AdminHubTile(
                icon: Icons.push_pin_outlined,
                title: 'Relayed events',
                subtitle: 'Hide or pin upcoming events in the feed',
                onTap: () =>
                    Navigator.pushNamed(context, AppRoutes.adminEvents),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AdminHubTile extends StatelessWidget {
  const _AdminHubTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(16),
      borderRadius: 16,
      border: Border.all(color: AppColors.divider),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: const BoxDecoration(
              color: AppColors.primaryLight,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: AppColors.primaryDark),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          const Icon(Icons.chevron_right, color: AppColors.textSecondary),
        ],
      ),
    );
  }
}
