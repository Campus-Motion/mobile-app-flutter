import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/constants/typography.dart';
import 'package:mobile_app/models/event.dart';
import 'package:mobile_app/models/organization.dart';
import 'package:mobile_app/widgets/app_card.dart';
import 'package:mobile_app/widgets/event_date_tile.dart';
import 'package:mobile_app/widgets/event_sport_tile.dart';
import 'package:mobile_app/widgets/source_badge.dart';

/// Preview card for an upcoming [Event].
///
/// Defaults to the compact square tile used in horizontal sliders: an
/// [EventSportTile] with the start time, the title, then a relative countdown
/// within the next 7 days (else the date) and who is going. Set
/// [fullWidth] to `true` for vertical event lists (such as the events feed),
/// showing the organizing club logo and name, a pin indicator when pinned,
/// and [SourceBadge] when relayed from Strava, then an optional [footer].
class EventPreviewCard extends StatelessWidget {
  final Event event;
  final VoidCallback? onTap;
  final bool fullWidth;
  final DateTime? now;

  /// Content below the full-width card's details (e.g. admin actions).
  final Widget? footer;

  static const double size = 140;

  const EventPreviewCard({
    super.key,
    required this.event,
    this.onTap,
    this.fullWidth = false,
    this.now,
    this.footer,
  });

  /// Returns a short relative countdown label for an upcoming [startTime]
  /// within the next 7 calendar days (`'Today'`, `'Tomorrow'`, or `'In N days'`),
  /// or `null` when [startTime] is in the past or more than 7 days away.
  static String? formatRelativeCountdown(DateTime startTime, {DateTime? now}) {
    final reference = (now ?? DateTime.now()).toLocal();
    final start = startTime.toLocal();
    if (start.isBefore(reference)) return null;

    final todayDate = DateTime.utc(
      reference.year,
      reference.month,
      reference.day,
    );
    final startDate = DateTime.utc(start.year, start.month, start.day);
    final dayDifference = startDate.difference(todayDate).inDays;

    if (dayDifference > 7) return null;
    if (dayDifference == 0) return 'Today';
    if (dayDifference == 1) return 'Tomorrow';
    return 'In $dayDifference days';
  }

  @override
  Widget build(BuildContext context) {
    final dateFormat = DateFormat('MMM d, HH:mm');
    if (fullWidth) {
      return _buildFeedCard(dateFormat);
    }

    final start = event.startTime.toLocal();
    final countdown = formatRelativeCountdown(start, now: now);
    // Sign-ups for relayed events happen on Strava, so no count here.
    final going = event.source == EventSource.strava
        ? null
        : '${event.participantCount} going';

    return SizedBox(
      width: size,
      child: AppCard(
        margin: const EdgeInsets.only(right: 12),
        padding: const EdgeInsets.all(12),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                EventSportTile(sport: event.sport),
                const SizedBox(width: 8),
                // Scales down rather than clipping at large text sizes.
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      DateFormat('HH:mm').format(start),
                      maxLines: 1,
                      style: AppType.display(
                        18,
                        color: AppColors.primaryDark,
                        weight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final lineHeight =
                      MediaQuery.textScalerOf(context).scale(14) * 1.2;
                  final maxLines = constraints.maxHeight.isFinite
                      ? (constraints.maxHeight / lineHeight).floor().clamp(1, 2)
                      : 2;
                  return Align(
                    alignment: Alignment.bottomLeft,
                    child: Text(
                      event.title,
                      maxLines: maxLines,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        height: 1.2,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 4),
            Text(
              [
                countdown ?? DateFormat('EEE d MMM').format(start),
                ?going,
              ].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
                height: 1.2,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFeedCard(DateFormat dateFormat) {
    final organization = event.organization;
    final location = event.location?.trim();

    return AppCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      border: event.isPinned
          ? Border.all(color: AppColors.primary.withValues(alpha: 0.35))
          : null,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              EventDateTile(
                date: event.startTime,
                relayed: event.source == EventSource.strava,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              if (organization != null)
                                _OrganizationLogo(organization: organization)
                              else
                                const CircleAvatar(
                                  radius: 14,
                                  backgroundColor: AppColors.primaryLight,
                                  child: Icon(
                                    Icons.event,
                                    size: 16,
                                    color: AppColors.primary,
                                  ),
                                ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  organization?.name ?? 'Campus Motion',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (event.isPinned) ...[
                          const SizedBox(width: 8),
                          const Tooltip(
                            message: 'Pinned event',
                            child: Icon(
                              Icons.push_pin,
                              size: 16,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      event.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        height: 1.25,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(
                          Icons.schedule,
                          size: 14,
                          color: AppColors.textSecondary,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            dateFormat.format(event.startTime),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (location != null && location.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(
                            Icons.location_on_outlined,
                            size: 14,
                            color: AppColors.textSecondary,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              location,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    // Relayed events say where they come from under the details,
                    // so the header row stays clear on narrow screens.
                    if (event.source == EventSource.strava) ...[
                      const SizedBox(height: 8),
                      const SourceBadge(),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (footer != null) ...[const SizedBox(height: 12), footer!],
        ],
      ),
    );
  }
}

class _OrganizationLogo extends StatelessWidget {
  const _OrganizationLogo({required this.organization});

  final OrganizationSummary organization;

  @override
  Widget build(BuildContext context) {
    final logo = organization.logoUrl;
    final hasLogo = logo != null && logo.isNotEmpty;
    final initials = organization.name
        .split(' ')
        .where((word) => word.isNotEmpty)
        .take(2)
        .map((word) => word[0].toUpperCase())
        .join();

    return CircleAvatar(
      radius: 14,
      backgroundColor: AppColors.primaryLight,
      foregroundImage: hasLogo ? NetworkImage(logo) : null,
      onForegroundImageError: hasLogo ? (_, _) {} : null,
      child: Text(
        initials.isNotEmpty ? initials : '?',
        style: const TextStyle(
          color: AppColors.primaryDark,
          fontWeight: FontWeight.bold,
          fontSize: 11,
        ),
      ),
    );
  }
}
