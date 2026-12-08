import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/models/event.dart';
import 'package:mobile_app/services/error_messages.dart';
import 'package:mobile_app/services/event_service.dart';
import 'package:mobile_app/widgets/empty_state.dart';
import 'package:mobile_app/widgets/error_state.dart';
import 'package:mobile_app/widgets/event_preview_card.dart';
import 'package:mobile_app/widgets/loading_state.dart';
import 'package:mobile_app/widgets/master_container.dart';

/// Formats a local calendar day relative to [now] for feed section headers.
String formatFeedDayLabel(DateTime date, DateTime now) {
  final targetDay = DateTime(date.year, date.month, date.day);
  final today = DateTime(now.year, now.month, now.day);
  final tomorrow = today.add(const Duration(days: 1));

  if (targetDay == today) return 'Today';
  if (targetDay == tomorrow) return 'Tomorrow';
  if (targetDay.year == today.year) {
    return DateFormat('EEEE, MMM d').format(targetDay);
  }
  return DateFormat('EEEE, MMM d, yyyy').format(targetDay);
}

/// Standalone screen showing upcoming Campus Motion and partner club events.
class FeedIndexScreen extends StatelessWidget {
  const FeedIndexScreen({
    super.key,
    this.pageSize = EventsFeedView.defaultPageSize,
    this.nowProvider,
  });

  final int pageSize;
  final DateTime Function()? nowProvider;

  @override
  Widget build(BuildContext context) {
    return MasterContainer(
      scrollable: false,
      padding: EdgeInsets.zero,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 24, 4),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(
                  Icons.arrow_back_ios,
                  color: AppColors.textPrimary,
                ),
                tooltip: 'Back',
                onPressed: () => Navigator.pop(context),
              ),
              const SizedBox(width: 4),
              const Expanded(
                child: Text(
                  'Events Feed',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: EventsFeedView(pageSize: pageSize, nowProvider: nowProvider),
        ),
      ],
    );
  }
}

/// Paginated, day-grouped upcoming events list reused by [FeedIndexScreen]
/// and the Social screen's Feed tab.
class EventsFeedView extends StatefulWidget {
  const EventsFeedView({
    super.key,
    this.pageSize = defaultPageSize,
    this.nowProvider,
  });

  static const int defaultPageSize = 20;
  static const double _loadMoreThresholdPx = 300;

  final int pageSize;
  final DateTime Function()? nowProvider;

  @override
  State<EventsFeedView> createState() => _EventsFeedViewState();
}

class _EventsFeedViewState extends State<EventsFeedView> {
  final EventService _eventService = EventService();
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

  DateTime _now() => (widget.nowProvider ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _loadInitial();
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

  Future<void> _loadInitial() async {
    final now = _now();
    final generation = ++_loadGeneration;
    _afterThreshold = now;

    setState(() {
      _isInitialLoading = true;
      _errorMessage = null;
      _loadMoreError = null;
    });

    try {
      final page = await _eventService.getEvents(
        limit: widget.pageSize,
        offset: '0',
        after: now.toUtc().toIso8601String(),
      );
      if (!mounted || generation != _loadGeneration) return;

      final fresh = _deduplicateUpcoming(page, now, existingIds: const {});
      setState(() {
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
      setState(() {
        _isInitialLoading = false;
        _isRefreshing = false;
        _errorMessage = friendlyErrorMessage(
          e,
          action: 'Could not load events',
        );
      });
    }
  }

  Future<void> _refresh() async {
    final now = _now();
    final generation = ++_loadGeneration;
    _afterThreshold = now;
    _isRefreshing = true;

    try {
      final page = await _eventService.getEvents(
        limit: widget.pageSize,
        offset: '0',
        after: now.toUtc().toIso8601String(),
      );
      if (!mounted || generation != _loadGeneration) return;

      final fresh = _deduplicateUpcoming(page, now, existingIds: const {});
      setState(() {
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
      setState(() {
        _isRefreshing = false;
      });
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(e, action: 'Could not refresh events'),
          ),
        ),
      );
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

  Future<void> _openEventDetails(Event event) async {
    await Navigator.pushNamed(
      context,
      AppRoutes.eventDetails,
      arguments: event.id,
    );
    if (!mounted) return;
    await _refresh();
  }

  List<_FeedEntry> _buildEntries() {
    int compareEvents(Event a, Event b) {
      final byStart = a.startTime.compareTo(b.startTime);
      return byStart != 0 ? byStart : a.id.compareTo(b.id);
    }

    final pinned = _events.where((e) => e.isPinned).toList()
      ..sort(compareEvents);
    final regular = _events.where((e) => !e.isPinned).toList()
      ..sort(compareEvents);

    final entries = <_FeedEntry>[];
    if (pinned.isNotEmpty) {
      entries.add(const _FeedHeaderEntry('Pinned', isPinned: true));
      entries.addAll(pinned.map(_FeedEventEntry.new));
    }

    DateTime? currentDay;
    final now = _now();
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
    if (_isInitialLoading) {
      return const LoadingState();
    }

    if (_errorMessage != null) {
      return ErrorState(message: _errorMessage!, onRetry: _loadInitial);
    }

    if (_events.isEmpty) {
      return RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _refresh,
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: const EmptyState(
                icon: Icons.event_busy_outlined,
                title: 'No upcoming events',
                subtitle:
                    'Pull to refresh or check back soon for campus and club events.',
              ),
            ),
          ),
        ),
      );
    }

    final entries = _buildEntries();
    final showFooter = _isLoadingMore || _loadMoreError != null;

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _refresh,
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
              return ErrorState(
                message: _loadMoreError!,
                onRetry: _loadNextPage,
              );
            }

            final entry = entries[index];
            return switch (entry) {
              _FeedHeaderEntry() => Padding(
                padding: EdgeInsets.fromLTRB(0, index == 0 ? 0 : 16, 0, 8),
                child: Row(
                  children: [
                    if (entry.isPinned) ...[
                      const Icon(
                        Icons.push_pin,
                        size: 16,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(
                        entry.label,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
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
  const _FeedHeaderEntry(this.label, {this.isPinned = false});

  final String label;
  final bool isPinned;
}

final class _FeedEventEntry extends _FeedEntry {
  const _FeedEventEntry(this.event);

  final Event event;
}
