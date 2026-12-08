import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/models/event.dart';
import 'package:mobile_app/services/error_messages.dart';
import 'package:mobile_app/services/event_service.dart';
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
      final page = await _eventService.getEvents(
        limit: widget.pageSize,
        offset: '0',
        after: now.toUtc().toIso8601String(),
      );
      if (!mounted || generation != _loadGeneration) return;

      final fresh = _deduplicateUpcoming(page, now, existingIds: const {});
      setState(() {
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

  void _openEventDetails(Event event) {
    Navigator.pushNamed(context, AppRoutes.eventDetails, arguments: event.id);
  }

  List<_FeedEntry> _buildEntries() {
    final now = _now();
    int compareEvents(Event a, Event b) {
      final byStart = a.startTime.compareTo(b.startTime);
      return byStart != 0 ? byStart : a.id.compareTo(b.id);
    }

    final upcoming = _events.where((e) => e.startTime.isAfter(now));
    final pinned = upcoming.where((e) => e.isPinned).toList()
      ..sort(compareEvents);
    final regular = upcoming.where((e) => !e.isPinned).toList()
      ..sort(compareEvents);

    final entries = <_FeedEntry>[];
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
