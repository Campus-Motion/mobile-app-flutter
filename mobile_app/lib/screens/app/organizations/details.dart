import 'package:flutter/material.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/models/activity_type.dart';
import 'package:mobile_app/models/event.dart';
import 'package:mobile_app/models/organization.dart';
import 'package:mobile_app/screens/app/organizations/follow_toggle.dart';
import 'package:mobile_app/services/error_messages.dart';
import 'package:mobile_app/services/organization_service.dart';
import 'package:mobile_app/widgets/empty_state.dart';
import 'package:mobile_app/widgets/error_state.dart';
import 'package:mobile_app/widgets/event_preview_card.dart';
import 'package:mobile_app/widgets/follow_button.dart';
import 'package:mobile_app/widgets/loading_state.dart';
import 'package:mobile_app/widgets/master_container.dart';
import 'package:mobile_app/widgets/organization_avatar.dart';
import 'package:mobile_app/widgets/screen_header.dart';
import 'package:mobile_app/widgets/source_badge.dart';
import 'package:url_launcher/url_launcher.dart';

/// A partner club's page: description, sports, follow toggle, link to its
/// Strava page and upcoming events.
class OrganizationDetailsScreen extends StatefulWidget {
  const OrganizationDetailsScreen({super.key, required this.organizationId});

  /// Null when the route was opened without a valid id.
  final int? organizationId;

  @override
  State<OrganizationDetailsScreen> createState() =>
      _OrganizationDetailsScreenState();
}

class _OrganizationDetailsScreenState extends State<OrganizationDetailsScreen>
    with OrganizationFollowToggle {
  final OrganizationService _service = OrganizationService();

  Organization? _organization;
  List<Event> _events = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final id = widget.organizationId;
    if (id == null) {
      setState(() {
        _isLoading = false;
        _error = 'This club could not be found.';
      });
      return;
    }
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      await OrganizationFollowToggle.pendingFollows();
      final results = await Future.wait<Object>([
        _service.getOrganization(id),
        _service.getOrganizationEvents(
          id,
          after: DateTime.now().toUtc().toIso8601String(),
        ),
      ]);
      if (!mounted) return;
      setState(() {
        _organization = results[0] as Organization;
        _events = results[1] as List<Event>;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = friendlyErrorMessage(e, action: 'Could not load this club');
      });
    }
  }

  Future<void> _openStrava(String url) async {
    var opened = false;
    try {
      opened = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      opened = false;
    }
    if (opened || !mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Could not open Strava.')));
  }

  @override
  Widget build(BuildContext context) {
    return MasterContainer(
      padding: EdgeInsets.zero,
      onRefresh: widget.organizationId == null ? null : _load,
      children: [
        const ScreenHeader(title: 'Club'),
        if (_isLoading)
          const LoadingState(height: 300)
        else if (_error != null)
          ErrorState(
            message: _error!,
            retryLabel: 'Try again',
            onRetry: widget.organizationId == null ? null : _load,
          )
        else
          _buildContent(_organization!),
      ],
    );
  }

  Widget _buildContent(Organization organization) {
    final followers = organization.followerCount;
    final stravaUrl = organization.stravaUrl;
    final sports = organization.sportTypes
        .map((t) => ActivityType.fromKey(t).label)
        .toSet();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              OrganizationAvatar(organization: organization, radius: 36),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      organization.name,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        ?organization.city,
                        '$followers ${followers == 1 ? 'follower' : 'followers'}',
                      ].join(' · '),
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const SourceBadge(),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              FollowButton(
                isFollowing: organization.isFollowed,
                onPressed: () => toggleFollow(
                  organization,
                  (o) => setState(() => _organization = o),
                ),
              ),
              const Spacer(),
              if (isStravaClubUrl(stravaUrl))
                TextButton.icon(
                  onPressed: () => _openStrava(stravaUrl!),
                  icon: const Icon(Icons.open_in_new, size: 18),
                  label: const Text('View on Strava'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.primary,
                  ),
                ),
            ],
          ),
          if (organization.description.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              organization.description,
              style: const TextStyle(
                fontSize: 15,
                color: AppColors.textPrimary,
              ),
            ),
          ],
          if (sports.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final sport in sports)
                  Chip(
                    label: Text(sport),
                    backgroundColor: AppColors.surfaceLight,
                    side: const BorderSide(color: AppColors.divider),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 24),
          const Text(
            'Upcoming events',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          if (_events.isEmpty)
            const EmptyState(
              icon: Icons.event_busy_outlined,
              title: 'No upcoming events',
            )
          else
            SizedBox(
              height: EventPreviewCard.size,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                itemCount: _events.length,
                itemBuilder: (context, index) {
                  final event = _events[index];
                  return EventPreviewCard(
                    event: event,
                    onTap: () => Navigator.pushNamed(
                      context,
                      AppRoutes.eventDetails,
                      arguments: event.id,
                    ),
                  );
                },
              ),
            ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }
}
