import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/constants/typography.dart';
import 'package:mobile_app/models/event.dart';
import 'package:mobile_app/widgets/activity_card.dart';
import 'package:mobile_app/widgets/app_button.dart';
import 'package:mobile_app/widgets/app_card.dart';
import 'package:mobile_app/widgets/event_preview_card.dart';
import 'package:mobile_app/widgets/tab_field.dart';

/// The soonest upcoming event, shown large over the lower edge of the Home
/// field: sport art with the time to start, title, details, who is going and
/// the action.
///
/// Presentation only: the screen owns the join state. [joined] is null while
/// it is unknown, which shows Join as loading. Relayed events show
/// "View event" instead, since sign-ups happen on Strava.
class NextEventCard extends StatelessWidget {
  final Event event;
  final bool? joined;
  final bool joining;
  final VoidCallback onJoin;
  final VoidCallback onOpen;
  final DateTime? now;

  const NextEventCard({
    super.key,
    required this.event,
    required this.joined,
    required this.joining,
    required this.onJoin,
    required this.onOpen,
    this.now,
  });

  /// Time left before [start], as "2h40" within a day, else a day label.
  static String timeToStart(DateTime start, {DateTime? now}) {
    final left = start.difference(now ?? DateTime.now());
    if (left.isNegative) return 'Now';
    if (left.inHours < 24) {
      final minutes = (left.inMinutes % 60).toString().padLeft(2, '0');
      return '${left.inHours}h$minutes';
    }
    return EventPreviewCard.formatRelativeCountdown(start, now: now) ??
        DateFormat('d MMM').format(start.toLocal());
  }

  bool get _isRelayed => event.source == EventSource.strava;

  @override
  Widget build(BuildContext context) {
    final start = event.startTime.toLocal();
    final day =
        EventPreviewCard.formatRelativeCountdown(start, now: now) ??
        DateFormat('EEE d MMM').format(start);
    final details = [
      '$day, ${DateFormat('HH:mm').format(start)}',
      if (event.location != null && event.location!.trim().isNotEmpty)
        event.location!.trim(),
      if (event.distanceM != null)
        '${NumberFormat('0.0').format(event.distanceM! / 1000)} km',
    ].join(' · ');

    // Buttons grow with the text size so their labels never clip.
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
    final Widget action;
    if (_isRelayed) {
      action = AppButton(
        text: 'View event',
        width: 132 * scale,
        height: 48 * scale.clamp(1.0, 1.5),
        onPressed: onOpen,
      );
    } else if (joined == true) {
      action = const _JoinedPill();
    } else {
      action = AppButton(
        text: 'Join',
        icon: Icons.check_rounded,
        width: 112 * scale,
        height: 48 * scale.clamp(1.0, 1.5),
        isLoading: joining || joined == null,
        onPressed: onJoin,
      );
    }

    return AppCard(
      margin: EdgeInsets.zero,
      padding: EdgeInsets.zero,
      onTap: onOpen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _EventArt(
            sport: event.sport,
            badge: timeToStart(start, now: now),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  event.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.display(22, height: 1.15),
                ),
                const SizedBox(height: 6),
                Text(
                  details,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 16),
                // The action moves under the count when both do not fit.
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _isRelayed
                              ? Icons.groups_outlined
                              : Icons.group_outlined,
                          size: 20,
                          color: AppColors.primaryDark,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            // Participants of relayed events are managed on
                            // Strava.
                            _isRelayed
                                ? (event.organization?.name ?? 'Club event')
                                : '${event.participantCount} going',
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      child: action,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Green "You are in" pill shown once the user joined the event.
class _JoinedPill extends StatelessWidget {
  const _JoinedPill();

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.successDark,
        borderRadius: BorderRadius.circular(24),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.check_rounded, size: 20, color: AppColors.onPrimary),
          SizedBox(width: 6),
          Flexible(
            child: Text(
              'You are in',
              style: TextStyle(
                color: AppColors.onPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Art block at the top of the card: the sport colour with the track lanes
/// and a large sport icon, plus the time-to-start badge. Events carry no
/// photo yet.
class _EventArt extends StatelessWidget {
  final String? sport;
  final String badge;

  const _EventArt({required this.sport, required this.badge});

  @override
  Widget build(BuildContext context) {
    final hasSport = sport != null && sport!.isNotEmpty;
    final color = hasSport
        ? ActivityCard.getActivityColor(sport!)
        : AppColors.primary;
    return Container(
      height: 112,
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(color, AppColors.onPrimary, 0.55)!,
            Color.lerp(color, AppColors.onPrimary, 0.2)!,
          ],
        ),
      ),
      child: Stack(
        children: [
          const Positioned.fill(
            child: CustomPaint(painter: TrackLanesPainter()),
          ),
          if (hasSport)
            Positioned(
              left: 16,
              bottom: -18,
              child: ExcludeSemantics(
                child: Icon(
                  ActivityCard.getActivityIcon(sport!),
                  size: 120,
                  color: AppColors.onPrimary.withValues(alpha: 0.45),
                ),
              ),
            ),
          Positioned(
            right: 14,
            top: 14,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.cardBackground,
                borderRadius: BorderRadius.circular(14),
                boxShadow: [BoxShadow(color: AppColors.shadow, blurRadius: 12)],
              ),
              child: Column(
                children: [
                  Text(
                    badge,
                    style: AppType.display(20, color: AppColors.primaryDark),
                  ),
                  const Text(
                    'TO START',
                    style: TextStyle(
                      color: AppColors.primaryDark,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
