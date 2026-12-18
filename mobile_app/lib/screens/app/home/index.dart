import 'package:flutter/material.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/models/event.dart';
import 'package:mobile_app/models/news_item.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/error_messages.dart';
import 'package:mobile_app/services/event_service.dart';
import 'package:mobile_app/services/news_service.dart';
import 'package:mobile_app/widgets/app_card.dart';
import 'package:mobile_app/widgets/bottom_bar.dart';
import 'package:mobile_app/widgets/empty_state.dart';
import 'package:mobile_app/widgets/error_state.dart';
import 'package:mobile_app/widgets/event_preview_card.dart';
import 'package:mobile_app/widgets/home_field.dart';
import 'package:mobile_app/widgets/loading_state.dart';
import 'package:mobile_app/widgets/master_container.dart';
import 'package:mobile_app/widgets/news_article_sheet.dart';
import 'package:mobile_app/widgets/news_card.dart';
import 'package:mobile_app/widgets/next_event_card.dart';
import 'package:mobile_app/widgets/rise.dart';
import 'package:mobile_app/widgets/section_header.dart';

class HomeIndexScreen extends StatefulWidget {
  const HomeIndexScreen({super.key});

  /// Number of upcoming events loaded for the next card and the slider.
  static const int eventsLimit = 20;

  /// Number of events loaded for the week's figures; more shows "N+".
  static const int weekLimit = 100;

  @override
  State<HomeIndexScreen> createState() => _HomeIndexScreenState();
}

class _HomeIndexScreenState extends State<HomeIndexScreen> {
  final NewsService _newsService = NewsService();
  final EventService _eventService = EventService();

  late Future<List<NewsItem>> _newsFuture;

  // The last loaded events stay on screen while a reload runs, so the
  // figures and cards do not flash or replay their entrance.
  List<Event>? _events;
  HomeWeekFigures? _week;
  Object? _eventsError;

  // Join state of the next event, owned here so that the card and the
  // field's sign-ups stay in step.
  int? _joinEventId;
  bool? _isJoined;
  bool _isJoining = false;

  @override
  void initState() {
    super.initState();
    _newsFuture = _newsService.fetchLatestNews();
    _loadEvents();
  }

  void _retryNews() {
    setState(() {
      _newsFuture = _newsService.fetchLatestNews();
    });
  }

  Future<void> _loadEvents() async {
    final now = DateTime.now();
    final after = now.toUtc().toIso8601String();
    final pageRequest = _eventService.getEvents(
      limit: HomeIndexScreen.eventsLimit,
      after: after,
    );
    // The figures cover the whole week; if this request fails they stay
    // hidden and the cards still show.
    final weekRequest = _eventService
        .getEvents(
          limit: HomeIndexScreen.weekLimit,
          after: after,
          before: now.add(const Duration(days: 7)).toUtc().toIso8601String(),
        )
        .then<List<Event>?>((events) => events, onError: (_) => null);
    try {
      final page = await pageRequest;
      final week = await weekRequest;
      if (!mounted) return;
      setState(() {
        _events = page;
        _week = week == null
            ? null
            : HomeWeekFigures.of(
                week,
                capped: week.length >= HomeIndexScreen.weekLimit,
              );
        _eventsError = null;
      });
      _syncJoinState();
    } catch (e) {
      await weekRequest;
      if (!mounted) return;
      if (_events == null) {
        setState(() => _eventsError = e);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(e, action: 'Could not refresh events'),
            ),
          ),
        );
      }
    }
  }

  void _retryEvents() {
    setState(() => _eventsError = null);
    _loadEvents();
  }

  Future<void> _refreshDashboard() async {
    // The user may have joined or left the next event elsewhere.
    _joinEventId = null;
    setState(() {
      _newsFuture = _newsService.fetchLatestNews();
    });
    await Future.wait([_newsFuture, _loadEvents()]);
  }

  /// The soonest event: pinned events come first in the API order.
  Event? get _nextEvent {
    final events = _events;
    if (events == null || events.isEmpty) return null;
    return events.reduce((a, b) => b.startTime.isBefore(a.startTime) ? b : a);
  }

  /// Loads whether the user joined the next event, once per event.
  Future<void> _syncJoinState() async {
    final next = _nextEvent;
    if (next == null ||
        next.source == EventSource.strava ||
        next.id == _joinEventId) {
      return;
    }
    setState(() {
      _joinEventId = next.id;
      _isJoined = null;
    });
    final me = AuthService().currentUser;
    bool joined;
    try {
      final participants = await _eventService.getParticipants(next.id);
      joined = me != null && participants.any((p) => p.id == me.id);
    } catch (_) {
      // Without the list, Home still offers Join; the server has the truth.
      joined = false;
    }
    if (!mounted || _joinEventId != next.id) return;
    setState(() => _isJoined = joined);
  }

  Future<void> _join(Event event) async {
    setState(() => _isJoining = true);
    try {
      await _eventService.joinEvent(event.id);
      if (!mounted) return;
      setState(() {
        _isJoined = true;
        _isJoining = false;
      });
      // Reload so that "N going" and the week's sign-ups include the user.
      await _loadEvents();
    } catch (e) {
      if (!mounted) return;
      setState(() => _isJoining = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(e, action: 'Could not join this event'),
          ),
        ),
      );
    }
  }

  Future<void> _openRoute(String route, {Object? arguments}) async {
    await Navigator.pushNamed(context, route, arguments: arguments);
    if (!mounted) return;
    // The user may have joined or left an event there.
    _joinEventId = null;
    _loadEvents();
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
    final events = _events;
    final next = _nextEvent;

    final Widget nextCard;
    if (events == null && _eventsError != null) {
      nextCard = AppCard(
        margin: EdgeInsets.zero,
        child: ErrorState(
          message: friendlyErrorMessage(
            _eventsError!,
            action: 'Could not load events',
          ),
          onRetry: _retryEvents,
        ),
      );
    } else if (events == null) {
      nextCard = const LoadingState(height: 160);
    } else if (next == null) {
      nextCard = const AppCard(
        margin: EdgeInsets.zero,
        child: EmptyState(
          title: 'No upcoming events',
          icon: Icons.event_busy_outlined,
        ),
      );
    } else {
      nextCard = NextEventCard(
        key: ValueKey(next.id),
        event: next,
        joined: _joinEventId == next.id ? _isJoined : null,
        joining: _isJoining,
        onJoin: () => _join(next),
        onOpen: () => _openRoute(AppRoutes.eventDetails, arguments: next.id),
      );
    }

    final moreEvents = (events ?? const <Event>[])
        .where((e) => e != next)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HomeField(figures: _week),
        // The next event card straddles the lower edge of the field.
        Stack(
          clipBehavior: Clip.none,
          children: [
            // Starts one pixel higher to hide the seam with the field.
            const Positioned(
              top: -1,
              left: 0,
              right: 0,
              height: HomeField.overlap + 1,
              child: ColoredBox(color: AppColors.primaryDark),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Rise(order: 0, child: nextCard),
            ),
          ],
        ),
        // Only once events are in: no heading above an empty space.
        if (events != null) ...[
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
        ],
        if (moreEvents.isNotEmpty) ...[
          const SizedBox(height: 12),
          SizedBox(
            height: EventPreviewCard.size,
            child: Rise(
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
                    onTap: () =>
                        _openRoute(AppRoutes.eventDetails, arguments: event.id),
                  );
                },
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildNews() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(title: 'Latest news'),
          const SizedBox(height: 16),
          Rise(
            order: 2,
            child: FutureBuilder<List<NewsItem>>(
              future: _newsFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const LoadingState(height: 160);
                } else if (snapshot.hasError) {
                  return ErrorState(
                    message: friendlyErrorMessage(
                      snapshot.error!,
                      action: 'Could not load news',
                    ),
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
