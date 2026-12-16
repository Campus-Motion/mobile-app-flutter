import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mobile_app/constants/typography.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/models/event.dart';
import 'package:mobile_app/services/error_messages.dart';
import 'package:mobile_app/services/event_service.dart';
import 'package:mobile_app/services/organization_service.dart';
import 'package:mobile_app/widgets/app_button.dart';
import 'package:mobile_app/widgets/empty_state.dart';
import 'package:mobile_app/widgets/error_state.dart';
import 'package:mobile_app/widgets/event_preview_card.dart';
import 'package:mobile_app/widgets/loading_state.dart';

/// Formats a local calendar day relative to [now] for feed section headers.
String formatFeedDayLabel(DateTime date, DateTime now) {
  final targetDay = DateTime(date.year, date.month, date.day);
  final today = DateTime(now.year, now.month, now.day);
  final tomorrow = DateTime(today.year, today.month, today.day + 1);

  if (targetDay == today) return 'Today';
  if (targetDay == tomorrow) return 'Tomorrow';
  if (targetDay.year == today.year) {
    return DateFormat('EEEE, MMM d').format(targetDay);
  }
  return DateFormat('EEEE, MMM d, yyyy').format(targetDay);
}

/// Paginated, day-grouped upcoming events list reused by `FeedIndexScreen`
/// and the Social screen's Feed tab. Events of followed clubs come first,
/// and a "Following only" chip narrows the list to them.
class EventsFeedView extends StatefulWidget {
  const EventsFeedView({
    super.key,
    this.pageSize = defaultPageSize,
    this.nowProvider,
    this.onBrowseClubs,
  });

  static const int defaultPageSize = 20;
  static const int clubEventsLimit = 5;
  static const Duration clubEventsWindow = Duration(days: 14);

  /// How far back "Happening now" looks for events that have not ended yet.
  static const Duration ongoingEventsWindow = Duration(days: 7);
  static const int ongoingEventsLimit = 100;
  static const double _loadMoreThresholdPx = 300;

  final int pageSize;
  final DateTime Function()? nowProvider;

  /// Opens the clubs directory from the "Following only" empty state.
  final VoidCallback? onBrowseClubs;

  @override
  State<EventsFeedView> createState() => _EventsFeedViewState();
}

class _EventsFeedViewState extends State<EventsFeedView> {
  final EventService _eventService = EventService();
  final OrganizationService _organizationService = OrganizationService();
  final ScrollController _scrollController = ScrollController();

  final List<Event> _events = [];
  DateTime _afterThreshold = DateTime.now();
  int _nextOffset = 0;
  bool _hasMore = true;
  bool _isInitialLoading = true;
  bool _isLoadingMore = false;
  bool _isRefreshing = false;
  String? _errorMessage;
  String? _loadMoreError;
  int _loadGeneration = 0;
  bool _followedOnly = false;
  bool _followsAnyClub = false;
  List<Event> _clubEvents = const [];
  List<Event> _ongoingEvents = const [];

  DateTime _now() => (widget.nowProvider ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _fetchFirstPage(isRefresh: false);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    if (_scrollController.position.extentAfter <
            EventsFeedView._loadMoreThresholdPx &&
        !_isInitialLoading &&
        !_isLoadingMore &&
        !_isRefreshing &&
        _hasMore &&
        _loadMoreError == null) {
      _loadNextPage();
    }
  }

  Future<void> _fetchFirstPage({required bool isRefresh}) async {
    final now = _now();
    final generation = ++_loadGeneration;

    if (isRefresh) {
      setState(() {
        _isRefreshing = true;
        _isLoadingMore = false;
        _loadMoreError = null;
      });
    } else {
      setState(() {
        _isInitialLoading = true;
        _isLoadingMore = false;
        _errorMessage = null;
        _loadMoreError = null;
      });
    }

    try {
      final after = now.toUtc().toIso8601String();
      // The followed clubs come first: `followed_only` is only sent when the
      // user follows a club, so a backend without it keeps the plain feed.
      final followsAnyClub = await _organizationService
          .getFollowedOrganizations()
          .then((clubs) => clubs.isNotEmpty, onError: (_) => false);
      if (!mounted || generation != _loadGeneration) return;

      final showsClubSection = followsAnyClub && !_followedOnly;
      final results = await Future.wait<List<Event>>([
        // With the chip on and no club followed, the list is simply empty.
        if (followsAnyClub || !_followedOnly)
          _eventService.getEvents(
            limit: widget.pageSize,
            offset: '0',
            after: after,
            followedOnly: _followedOnly,
          )
        else
          Future.value(const <Event>[]),
        // A failing club section only hides the section, never the feed.
        if (showsClubSection)
          _eventService
              .getEvents(
                limit: EventsFeedView.clubEventsLimit,
                after: after,
                followedOnly: true,
              )
              .catchError((Object _) => const <Event>[]),
        // Events that started but have not ended, as the Sport tab used to
        // list them; a failure only hides "Happening now".
        if (followsAnyClub || !_followedOnly)
          _eventService
              .getEvents(
                limit: EventsFeedView.ongoingEventsLimit,
                after: now
                    .subtract(EventsFeedView.ongoingEventsWindow)
                    .toUtc()
                    .toIso8601String(),
                before: after,
                followedOnly: _followedOnly,
              )
              .catchError((Object _) => const <Event>[])
        else
          Future.value(const <Event>[]),
      ]);
      if (!mounted || generation != _loadGeneration) return;

      final page = results[0];
      final ongoing = results.last
          .where((e) => !e.startTime.isAfter(now) && e.endTime.isAfter(now))
          .toList();
      final windowEnd = now.add(EventsFeedView.clubEventsWindow);
      final clubEvents = !showsClubSection
          ? const <Event>[]
          : results[1]
                .where(
                  (e) =>
                      !e.isPinned &&
                      e.startTime.isAfter(now) &&
                      e.startTime.isBefore(windowEnd),
                )
                .toList();
      final fresh = _deduplicateUpcoming(page, now, existingIds: const {});
      setState(() {
        _followsAnyClub = followsAnyClub;
        _clubEvents = clubEvents;
        _ongoingEvents = ongoing;
        _afterThreshold = now;
        _events
          ..clear()
          ..addAll(fresh);
        _nextOffset = page.length;
        _hasMore = page.length >= widget.pageSize;
        _isInitialLoading = false;
        _isLoadingMore = false;
        _isRefreshing = false;
        _errorMessage = null;
        _loadMoreError = null;
      });
    } catch (e) {
      if (!mounted || generation != _loadGeneration) return;
      if (isRefresh) {
        setState(() {
          _isRefreshing = false;
          _isLoadingMore = false;
          _loadMoreError = null;
        });
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(e, action: 'Could not refresh events'),
            ),
          ),
        );
      } else {
        setState(() {
          _isInitialLoading = false;
          _isLoadingMore = false;
          _isRefreshing = false;
          _errorMessage = friendlyErrorMessage(
            e,
            action: 'Could not load events',
          );
        });
      }
    }
  }

  Future<void> _loadNextPage() async {
    if (_isLoadingMore || _isInitialLoading || _isRefreshing || !_hasMore) {
      return;
    }

    final generation = _loadGeneration;
    final requestOffset = _nextOffset;

    setState(() {
      _isLoadingMore = true;
      _loadMoreError = null;
    });

    try {
      final page = await _eventService.getEvents(
        limit: widget.pageSize,
        offset: requestOffset.toString(),
        after: _afterThreshold.toUtc().toIso8601String(),
        followedOnly: _followedOnly,
      );
      if (!mounted || generation != _loadGeneration) return;

      final existingIds = _events.map((e) => e.id).toSet();
      final fresh = _deduplicateUpcoming(
        page,
        _afterThreshold,
        existingIds: existingIds,
      );
      setState(() {
        _events.addAll(fresh);
        _nextOffset = requestOffset + page.length;
        _hasMore = page.length >= widget.pageSize;
        _isLoadingMore = false;
        _loadMoreError = null;
      });
    } catch (e) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _isLoadingMore = false;
        _loadMoreError = friendlyErrorMessage(
          e,
          action: 'Could not load more events',
        );
      });
    }
  }

  List<Event> _deduplicateUpcoming(
    List<Event> events,
    DateTime threshold, {
    required Set<int> existingIds,
  }) {
    final seen = Set<int>.from(existingIds);
    final result = <Event>[];
    for (final event in events) {
      if (!event.startTime.isAfter(threshold)) continue;
      if (seen.add(event.id)) {
        result.add(event);
      }
    }
    return result;
  }

  void _setFollowedOnly(bool value) {
    if (value == _followedOnly) return;
    setState(() => _followedOnly = value);
    _fetchFirstPage(isRefresh: false);
  }

  void _openEventDetails(Event event) {
    Navigator.pushNamed(context, AppRoutes.eventDetails, arguments: event.id);
  }

  List<_FeedEntry> _buildEntries() {
    final now = _now();
    int compareEvents(Event a, Event b) {
      final byStart = a.startTime.compareTo(b.startTime);
      return byStart != 0 ? byStart : a.id.compareTo(b.id);
    }

    final clubEvents = _clubEvents.where((e) => e.startTime.isAfter(now));
    final clubEventIds = clubEvents.map((e) => e.id).toSet();
    final ongoing =
        _ongoingEvents
            .where(
              (e) =>
                  !e.startTime.isAfter(now) &&
                  e.endTime.isAfter(now) &&
                  !clubEventIds.contains(e.id),
            )
            .toList()
          ..sort(compareEvents);
    final upcoming = _events.where(
      (e) => e.startTime.isAfter(now) && !clubEventIds.contains(e.id),
    );
    final pinned = upcoming.where((e) => e.isPinned).toList()
      ..sort(compareEvents);
    final regular = upcoming.where((e) => !e.isPinned).toList()
      ..sort(compareEvents);

    final entries = <_FeedEntry>[];
    if (clubEventIds.isNotEmpty) {
      entries.add(const _FeedHeaderEntry('From your clubs', isSection: true));
      entries.addAll(clubEvents.map(_FeedEventEntry.new));
      if (upcoming.isNotEmpty || ongoing.isNotEmpty) {
        entries.add(
          const _FeedHeaderEntry('All upcoming events', isSection: true),
        );
      }
    }
    if (ongoing.isNotEmpty) {
      entries.add(const _FeedHeaderEntry('Happening now'));
      entries.addAll(ongoing.map(_FeedEventEntry.new));
    }
    if (pinned.isNotEmpty) {
      entries.add(const _FeedHeaderEntry('Pinned', isPinned: true));
      entries.addAll(pinned.map(_FeedEventEntry.new));
    }

    DateTime? currentDay;
    for (final event in regular) {
      final eventDay = DateTime(
        event.startTime.year,
        event.startTime.month,
        event.startTime.day,
      );
      if (currentDay != eventDay) {
        currentDay = eventDay;
        entries.add(_FeedHeaderEntry(formatFeedDayLabel(eventDay, now)));
      }
      entries.add(_FeedEventEntry(event));
    }
    return entries;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
          child: Align(
            alignment: Alignment.centerLeft,
            child: FilterChip(
              label: const Text('Following only'),
              selected: _followedOnly,
              onSelected: _setFollowedOnly,
              selectedColor: AppColors.primaryLight,
              checkmarkColor: AppColors.primaryDark,
              labelStyle: TextStyle(
                color: _followedOnly
                    ? AppColors.primaryDark
                    : AppColors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        Expanded(child: _buildContent()),
      ],
    );
  }

  Widget _buildEmptyState() {
    if (!_followedOnly) {
      return const EmptyState(
        icon: Icons.event_busy_outlined,
        title: 'No upcoming events',
        subtitle:
            'Pull to refresh or check back soon for campus and club events.',
      );
    }
    if (_followsAnyClub) {
      return const EmptyState(
        icon: Icons.event_busy_outlined,
        title: 'No upcoming events from your clubs',
        subtitle: 'Pull to refresh or check back soon.',
      );
    }
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const EmptyState(
          icon: Icons.groups_outlined,
          title: 'You do not follow any club yet',
          subtitle:
              'Follow clubs from Social > Clubs to see their events here.',
        ),
        if (widget.onBrowseClubs != null)
          AppButton(
            text: 'Browse clubs',
            variant: AppButtonVariant.outline,
            onPressed: widget.onBrowseClubs,
            width: 200,
          ),
      ],
    );
  }

  Widget _buildContent() {
    if (_isInitialLoading) {
      return const LoadingState();
    }

    if (_errorMessage != null) {
      return ErrorState(
        message: _errorMessage!,
        onRetry: () => _fetchFirstPage(isRefresh: false),
      );
    }

    final entries = _buildEntries();
    final showLoadMoreAction =
        entries.isEmpty &&
        _hasMore &&
        !_isLoadingMore &&
        _loadMoreError == null;
    final showFooter =
        _isLoadingMore || _loadMoreError != null || showLoadMoreAction;

    if (entries.isEmpty && !showFooter) {
      return RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () => _fetchFirstPage(isRefresh: true),
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: _buildEmptyState(),
            ),
          ),
        ),
      );
    }

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: () => _fetchFirstPage(isRefresh: true),
      child: NotificationListener<OverscrollNotification>(
        onNotification: (notification) {
          if (notification.overscroll > 0 &&
              !_isInitialLoading &&
              !_isLoadingMore &&
              !_isRefreshing &&
              _hasMore &&
              _loadMoreError == null) {
            _loadNextPage();
          }
          return false;
        },
        child: ListView.builder(
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          itemCount: entries.length + (showFooter ? 1 : 0),
          itemBuilder: (context, index) {
            if (index == entries.length) {
              if (_isLoadingMore) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: LoadingState(height: 48),
                );
              }
              if (_loadMoreError != null) {
                return ErrorState(
                  message: _loadMoreError!,
                  onRetry: _loadNextPage,
                );
              }
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: Column(
                  children: [
                    const EmptyState(
                      icon: Icons.event_outlined,
                      title: 'Earlier events have started',
                      subtitle: 'Scroll or load more to see later events.',
                    ),
                    AppButton(
                      text: 'Load more events',
                      variant: AppButtonVariant.outline,
                      onPressed: _loadNextPage,
                      width: 200,
                    ),
                  ],
                ),
              );
            }

            final entry = entries[index];
            return switch (entry) {
              _FeedHeaderEntry() => Padding(
                padding: EdgeInsets.fromLTRB(
                  0,
                  index == 0 ? 0 : (entry.isSection ? 24 : 16),
                  0,
                  8,
                ),
                child: LayoutBuilder(
                  // The label takes only the width it needs, leaving at least
                  // 32 px of rule; long dates wrap instead of overflowing.
                  builder: (context, constraints) => Row(
                    children: [
                      if (entry.isPinned) ...[
                        const Icon(
                          Icons.push_pin,
                          size: 16,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 8),
                      ],
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth:
                              (constraints.maxWidth -
                                      (entry.isPinned ? 24 : 0) -
                                      44)
                                  .clamp(0, double.infinity),
                        ),
                        child: Text(
                          entry.label,
                          style: AppType.display(
                            entry.isSection ? 18 : 15,
                            color: AppColors.primaryDark,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(child: Divider(color: AppColors.divider)),
                    ],
                  ),
                ),
              ),
              _FeedEventEntry() => EventPreviewCard(
                event: entry.event,
                fullWidth: true,
                onTap: () => _openEventDetails(entry.event),
              ),
            };
          },
        ),
      ),
    );
  }
}

sealed class _FeedEntry {
  const _FeedEntry();
}

final class _FeedHeaderEntry extends _FeedEntry {
  const _FeedHeaderEntry(
    this.label, {
    this.isPinned = false,
    this.isSection = false,
  });

  final String label;
  final bool isPinned;

  /// A section title ("From your clubs") rather than a day or "Pinned".
  final bool isSection;
}

final class _FeedEventEntry extends _FeedEntry {
  const _FeedEventEntry(this.event);

  final Event event;
}
