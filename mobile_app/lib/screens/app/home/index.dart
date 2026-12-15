import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/constants/typography.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/error_messages.dart';
import 'package:mobile_app/widgets/activity_card.dart';
import 'package:mobile_app/widgets/app_button.dart';
import 'package:mobile_app/widgets/app_card.dart';
import 'package:mobile_app/widgets/bottom_bar.dart';
import 'package:mobile_app/widgets/event_preview_card.dart';
import 'package:mobile_app/widgets/empty_state.dart';
import 'package:mobile_app/widgets/error_state.dart';
import 'package:mobile_app/widgets/loading_state.dart';
import 'package:mobile_app/widgets/master_container.dart';
import 'package:mobile_app/widgets/news_article_sheet.dart';
import 'package:mobile_app/widgets/news_card.dart';
import 'package:mobile_app/widgets/section_header.dart';
import 'package:mobile_app/widgets/tab_field.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/models/news_item.dart';
import 'package:mobile_app/services/news_service.dart';
import 'package:mobile_app/models/event.dart';
import 'package:mobile_app/services/event_service.dart';

class HomeIndexScreen extends StatefulWidget {
  const HomeIndexScreen({super.key});

  /// Number of upcoming events loaded for the field figures and the slider.
  static const int eventsLimit = 20;

  @override
  State<HomeIndexScreen> createState() => _HomeIndexScreenState();
}

class _HomeIndexScreenState extends State<HomeIndexScreen> {
  final NewsService _newsService = NewsService();
  final EventService _eventService = EventService();

  late Future<List<NewsItem>> _newsFuture;
  late Future<List<Event>> _eventsFuture;

  @override
  void initState() {
    super.initState();
    _newsFuture = _newsService.fetchLatestNews();
    _eventsFuture = _loadUpcomingEvents();
  }

  void _retryEvents() {
    setState(() {
      _eventsFuture = _loadUpcomingEvents();
    });
  }

  void _retryNews() {
    setState(() {
      _newsFuture = _newsService.fetchLatestNews();
    });
  }

  Future<List<Event>> _loadUpcomingEvents() {
    return _eventService.getEvents(
      limit: HomeIndexScreen.eventsLimit,
      after: DateTime.now().toIso8601String(),
    );
  }

  Future<void> _refreshDashboard() async {
    setState(() {
      _newsFuture = _newsService.fetchLatestNews();
      _eventsFuture = _loadUpcomingEvents();
    });
    await Future.wait([_newsFuture, _eventsFuture]);
  }

  Future<void> _openRoute(String route, {Object? arguments}) async {
    await Navigator.pushNamed(context, route, arguments: arguments);
    if (!mounted) return;
    setState(() {
      _eventsFuture = _loadUpcomingEvents();
    });
  }

  void _openNewsArticle(NewsItem item) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.background,
      constraints: const BoxConstraints(maxWidth: MasterContainer.maxWidth),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => NewsArticleSheet(
        item: item,
        onClose: () => Navigator.of(sheetContext).pop(),
      ),
    );
  }

  Widget _buildEvents() {
    return FutureBuilder<List<Event>>(
      future: _eventsFuture,
      builder: (context, snapshot) {
        final loading = snapshot.connectionState == ConnectionState.waiting;
        final events = loading || snapshot.hasError
            ? const <Event>[]
            : (snapshot.data ?? const <Event>[]);

        // Pinned events come first in the API order, so pick the soonest.
        final next = events.isEmpty
            ? null
            : events.reduce(
                (a, b) => b.startTime.isBefore(a.startTime) ? b : a,
              );

        final Widget nextCard;
        if (loading) {
          nextCard = const LoadingState(height: 160);
        } else if (snapshot.hasError) {
          nextCard = AppCard(
            margin: EdgeInsets.zero,
            child: ErrorState(
              message: 'Failed to load events',
              onRetry: _retryEvents,
            ),
          );
        } else if (next == null) {
          nextCard = const AppCard(
            margin: EdgeInsets.zero,
            child: EmptyState(
              title: 'No upcoming events',
              icon: Icons.event_busy_outlined,
            ),
          );
        } else {
          nextCard = _NextEventCard(
            event: next,
            onOpen: () =>
                _openRoute(AppRoutes.eventDetails, arguments: next.id),
          );
        }

        final moreEvents = events.where((e) => e != next).toList();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _HomeField(events: events, showFigures: !loading),
            // The next event card straddles the lower edge of the field.
            Stack(
              clipBehavior: Clip.none,
              children: [
                // Starts one pixel higher to hide the seam with the field.
                const Positioned(
                  top: -1,
                  left: 0,
                  right: 0,
                  height: _HomeField.overlap + 1,
                  child: ColoredBox(color: AppColors.primaryDark),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: _Rise(order: 0, child: nextCard),
                ),
              ],
            ),
            const SizedBox(height: 32),
            SectionHeader(
              title: 'More events',
              padding: const EdgeInsets.symmetric(horizontal: 24.0),
              trailing: TextButton(
                onPressed: () => _openRoute(AppRoutes.feed),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.primaryDark,
                  minimumSize: const Size(48, 48),
                ),
                child: const Text(
                  'See all events',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ),
            if (moreEvents.isNotEmpty) ...[
              const SizedBox(height: 12),
              SizedBox(
                height: EventPreviewCard.size,
                child: _Rise(
                  order: 1,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    clipBehavior: Clip.none,
                    padding: const EdgeInsets.symmetric(horizontal: 24.0),
                    itemCount: moreEvents.length,
                    itemBuilder: (context, index) {
                      final event = moreEvents[index];
                      return EventPreviewCard(
                        event: event,
                        onTap: () => _openRoute(
                          AppRoutes.eventDetails,
                          arguments: event.id,
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildNews() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(title: 'Latest News'),
          const SizedBox(height: 16),
          _Rise(
            order: 2,
            child: FutureBuilder<List<NewsItem>>(
              future: _newsFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const LoadingState(height: 160);
                } else if (snapshot.hasError) {
                  return ErrorState(
                    message: 'Failed to load news',
                    onRetry: _retryNews,
                  );
                } else if (!snapshot.hasData || snapshot.data!.isEmpty) {
                  return const EmptyState(
                    title: 'No news available',
                    icon: Icons.newspaper_outlined,
                  );
                }

                return Column(
                  children: snapshot.data!
                      .map(
                        (item) => NewsCard(
                          item: item,
                          maxBodyLines: 4,
                          onTap: () => _openNewsArticle(item),
                        ),
                      )
                      .toList(),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MasterContainer(
      padding: EdgeInsets.zero,
      useSafeArea: false,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      backgroundColor: AppColors.surfaceWarm,
      onRefresh: _refreshDashboard,
      bottomNavigationBar: const CampusMotionBottomBar(currentIndex: 0),
      children: [
        _buildEvents(),
        const SizedBox(height: 32),
        _buildNews(),
        const SizedBox(height: 24),
      ],
    );
  }
}

/// The terracotta field at the top of Home: logo, heading and the week's
/// figures computed from the loaded upcoming events.
class _HomeField extends StatelessWidget {
  final List<Event> events;
  final bool showFigures;

  /// Height of the field colour continuing behind the next event card.
  static const double overlap = 56;

  const _HomeField({required this.events, required this.showFigures});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final weekEnd = now.add(const Duration(days: 7));
    final week = events.where((e) => e.startTime.isBefore(weekEnd)).toList();
    final signUps = week.fold<int>(0, (sum, e) => sum + e.participantCount);
    final km =
        week.fold<double>(0, (sum, e) => sum + (e.distanceM ?? 0)) / 1000;

    return TabField(
      leading: Semantics(
        label: 'Campus Motion',
        image: true,
        child: Image.asset(
          'assets/images/logo_peach.png',
          width: 140,
          color: Colors.white,
          colorBlendMode: BlendMode.srcIn,
          excludeFromSemantics: true,
        ),
      ),
      title: 'This week on campus',
      // Reserve the figures' height while events load.
      child: SizedBox(
        height: 72,
        child: showFigures
            ? Row(
                spacing: 16,
                children: [
                  _FieldFigure(
                    value: week.length.toDouble(),
                    label: week.length == 1 ? 'event' : 'events',
                  ),
                  _FieldFigure(
                    value: signUps.toDouble(),
                    label: signUps == 1 ? 'sign-up' : 'sign-ups',
                  ),
                  _FieldFigure(
                    value: km,
                    format: NumberFormat('0.#'),
                    label: 'km of routes',
                  ),
                ],
              )
            : null,
      ),
    );
  }
}

class _FieldFigure extends StatelessWidget {
  final double value;
  final NumberFormat? format;
  final String label;

  const _FieldFigure({required this.value, required this.label, this.format});

  String _text(double v) => format?.format(v) ?? '${v.round()}';

  @override
  Widget build(BuildContext context) {
    // Each figure takes an equal share of the row and scales down to fit
    // long values or large text sizes.
    return Expanded(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.topLeft,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Counts up from zero once, unless the user reduced motion.
            TweenAnimationBuilder<double>(
              tween: Tween(
                begin: MediaQuery.disableAnimationsOf(context) ? value : 0,
                end: value,
              ),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (context, v, _) => Text(
                // The final value is what assistive technology reads.
                _text(v),
                semanticsLabel: _text(value),
                style: AppType.display(
                  46,
                  color: Colors.white,
                  weight: FontWeight.w900,
                  height: 1.0,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The soonest upcoming event, shown large over the field's lower edge,
/// with a Join button for Campus Motion events.
class _NextEventCard extends StatefulWidget {
  final Event event;
  final VoidCallback onOpen;

  const _NextEventCard({required this.event, required this.onOpen});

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

  @override
  State<_NextEventCard> createState() => _NextEventCardState();
}

class _NextEventCardState extends State<_NextEventCard> {
  final EventService _eventService = EventService();

  bool? _isJoined;
  bool _isJoining = false;
  late int _going = widget.event.participantCount;

  bool get _isRelayed => widget.event.source == EventSource.strava;

  @override
  void initState() {
    super.initState();
    if (!_isRelayed) _loadJoined();
  }

  Future<void> _loadJoined() async {
    final me = AuthService().currentUser;
    try {
      final participants = await _eventService.getParticipants(widget.event.id);
      if (!mounted) return;
      setState(() {
        _isJoined = me != null && participants.any((p) => p.id == me.id);
      });
    } catch (_) {
      // Without the list, Home still offers Join; the server has the truth.
      if (mounted) setState(() => _isJoined = false);
    }
  }

  Future<void> _join() async {
    setState(() => _isJoining = true);
    try {
      await _eventService.joinEvent(widget.event.id);
      if (!mounted) return;
      setState(() {
        _isJoined = true;
        _isJoining = false;
        _going++;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isJoining = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(friendlyErrorMessage(e, action: 'join this event')),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final event = widget.event;
    final start = event.startTime.toLocal();
    final day =
        EventPreviewCard.formatRelativeCountdown(start) ??
        DateFormat('EEE d MMM').format(start);
    final details = [
      '$day, ${DateFormat('HH:mm').format(start)}',
      if (event.location != null && event.location!.trim().isNotEmpty)
        event.location!.trim(),
      if (event.distanceM != null)
        '${NumberFormat('0.0').format(event.distanceM! / 1000)} km',
    ].join(' · ');

    final Widget action;
    if (_isRelayed) {
      action = AppButton(
        text: 'View event',
        width: 132,
        height: 48,
        onPressed: widget.onOpen,
      );
    } else if (_isJoined == true) {
      action = const _JoinedPill();
    } else {
      action = AppButton(
        text: 'Join',
        icon: Icons.check_rounded,
        width: 112,
        height: 48,
        isLoading: _isJoining || _isJoined == null,
        onPressed: _join,
      );
    }

    return AppCard(
      margin: EdgeInsets.zero,
      padding: EdgeInsets.zero,
      onTap: widget.onOpen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _EventArt(
            sport: event.sport,
            badge: _NextEventCard.timeToStart(start),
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
                Row(
                  children: [
                    Icon(
                      _isRelayed ? Icons.groups_outlined : Icons.group_outlined,
                      size: 20,
                      color: AppColors.primaryDark,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        // Participants of relayed events are managed on Strava.
                        _isRelayed
                            ? (event.organization?.name ?? 'Club event')
                            : '$_going going',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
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
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: AppColors.successDark,
        borderRadius: BorderRadius.circular(24),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.check_rounded, size: 20, color: Colors.white),
          SizedBox(width: 6),
          Text(
            'You are in',
            style: TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

/// Art block at the top of the next event card: the sport colour with the
/// track lanes and a large sport icon, plus the time-to-start badge. Events
/// carry no photo yet.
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
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(color, Colors.white, 0.55)!,
            Color.lerp(color, Colors.white, 0.2)!,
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
                  color: Colors.white.withValues(alpha: 0.45),
                ),
              ),
            ),
          Positioned(
            right: 14,
            top: 14,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white,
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

/// Lifts its child into place on first build, later [order]s a little later.
/// It only moves: the content stays fully visible, and stays still when the
/// user reduced motion.
class _Rise extends StatelessWidget {
  final int order;
  final Widget child;

  const _Rise({required this.order, required this.child});

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final delay = order * 90;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 1, end: 0),
      duration: Duration(milliseconds: 520 + delay),
      curve: Interval(delay / (520 + delay), 1, curve: Curves.easeOutCubic),
      builder: (context, t, child) =>
          Transform.translate(offset: Offset(0, 18 * t), child: child),
      child: child,
    );
  }
}
