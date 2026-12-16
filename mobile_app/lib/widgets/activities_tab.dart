import 'package:flutter/material.dart';
import 'package:mobile_app/constants/activity_types.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/models/activity.dart';
import 'package:mobile_app/widgets/activity_card.dart';
import 'package:mobile_app/widgets/activity_sort_dropdown.dart';
import 'package:mobile_app/widgets/activity_type_filter_dropdown.dart';
import 'package:mobile_app/widgets/app_button.dart';
import 'package:mobile_app/widgets/app_card.dart';
import 'package:mobile_app/widgets/empty_state.dart';
import 'package:mobile_app/widgets/error_state.dart';
import 'package:mobile_app/widgets/loading_state.dart';
import 'package:mobile_app/widgets/search_field.dart';
import 'package:mobile_app/widgets/weekly_summary_card.dart';

/// Personal activities tab of the Activity Hub: start workout CTA, offline sync
/// banner, weekly summary, search/sort/type filter controls, and paginated list.
class ActivitiesTab extends StatefulWidget {
  final List<Activity> activities;
  final List<Activity> pendingActivities;
  final bool isLoading;
  final String? errorMessage;
  final bool hasMore;
  final bool isLoadingMore;
  final String? loadMoreErrorMessage;
  final bool isSyncingPending;
  final Future<void> Function() onRefresh;
  final VoidCallback onStartActivity;
  final VoidCallback onSyncPending;
  final VoidCallback onLoadMore;
  final ValueChanged<Activity> onActivityTap;
  final ValueChanged<Activity> onDeleteActivity;

  const ActivitiesTab({
    super.key,
    required this.activities,
    required this.pendingActivities,
    required this.isLoading,
    this.errorMessage,
    required this.hasMore,
    required this.isLoadingMore,
    this.loadMoreErrorMessage,
    required this.isSyncingPending,
    required this.onRefresh,
    required this.onStartActivity,
    required this.onSyncPending,
    required this.onLoadMore,
    required this.onActivityTap,
    required this.onDeleteActivity,
  });

  /// Filters [activities] by [selectedTypes] and case-insensitive title
  /// [searchQuery], then sorts a new list according to [sortOption].
  static List<Activity> filterAndSort({
    required List<Activity> activities,
    required Set<String> selectedTypes,
    required String searchQuery,
    required ActivitySortOption sortOption,
  }) {
    final normalizedQuery = searchQuery.trim().toLowerCase();
    final result = activities.where((activity) {
      if (!selectedTypes.contains(ActivityType.normalizeKey(activity.type))) {
        return false;
      }
      if (normalizedQuery.isNotEmpty &&
          !activity.title.toLowerCase().contains(normalizedQuery)) {
        return false;
      }
      return true;
    }).toList();

    int compareNewest(Activity a, Activity b) {
      final dateCompare = b.effectiveDate.compareTo(a.effectiveDate);
      if (dateCompare != 0) return dateCompare;
      return b.id.compareTo(a.id);
    }

    int compareNullableDesc(double? a, double? b) {
      final aVal = (a != null && a.isFinite) ? a : null;
      final bVal = (b != null && b.isFinite) ? b : null;
      if (aVal == null && bVal == null) return 0;
      if (aVal == null) return 1;
      if (bVal == null) return -1;
      return bVal.compareTo(aVal);
    }

    result.sort((a, b) {
      switch (sortOption) {
        case ActivitySortOption.newest:
          return compareNewest(a, b);
        case ActivitySortOption.longestDistance:
          final cmp = compareNullableDesc(a.distanceKm, b.distanceKm);
          return cmp != 0 ? cmp : compareNewest(a, b);
        case ActivitySortOption.longestDuration:
          final cmp = compareNullableDesc(a.duration, b.duration);
          return cmp != 0 ? cmp : compareNewest(a, b);
      }
    });

    return result;
  }

  @override
  State<ActivitiesTab> createState() => _ActivitiesTabState();
}

class _ActivitiesTabState extends State<ActivitiesTab>
    with WidgetsBindingObserver, AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  final Set<String> _selectedActivityTypes = Set<String>.from(
    ActivityType.allKeySet,
  );
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  bool _isSearchFocused = false;
  double _previousViewInsetBottom = 0;
  String _searchQuery = '';
  ActivitySortOption _sortOption = ActivitySortOption.newest;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _searchFocusNode.addListener(_onSearchFocusChanged);
  }

  void _onSearchFocusChanged() {
    if (_isSearchFocused != _searchFocusNode.hasFocus) {
      setState(() => _isSearchFocused = _searchFocusNode.hasFocus);
    }
  }

  @override
  void didChangeMetrics() {
    if (!mounted) return;
    final bottomInset = View.maybeOf(context)?.viewInsets.bottom ?? 0;
    if (_previousViewInsetBottom > 0 &&
        bottomInset == 0 &&
        _searchFocusNode.hasFocus) {
      setState(() => _isSearchFocused = false);
      _searchFocusNode.unfocus();
    }
    _previousViewInsetBottom = bottomInset;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchFocusNode.removeListener(_onSearchFocusChanged);
    _searchFocusNode.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _toggleActivityTypeFilter(String type) {
    setState(() {
      if (_selectedActivityTypes.contains(type)) {
        _selectedActivityTypes.remove(type);
      } else {
        _selectedActivityTypes.add(type);
      }
    });
  }

  void _clearSearch() {
    _searchController.clear();
    _searchFocusNode.unfocus();
    setState(() {
      _searchQuery = '';
      _isSearchFocused = false;
    });
  }

  void _confirmDelete(Activity activity) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Activity'),
        content: Text('Are you sure you want to delete "${activity.title}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              widget.onDeleteActivity(activity);
            },
            child: const Text(
              'Delete',
              style: TextStyle(color: AppColors.error),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPendingSyncCard() {
    final count = widget.pendingActivities.length;
    final label = count == 1
        ? '1 activity waiting to sync'
        : '$count activities waiting to sync';

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
      child: AppCard(
        key: const ValueKey<String>('pending_sync_card'),
        margin: EdgeInsets.zero,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.cloud_upload_outlined,
                  color: AppColors.warning,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Saved on this device. It will upload once you are back online.',
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
            AppButton(
              text: 'Sync now',
              icon: Icons.sync,
              variant: AppButtonVariant.outline,
              isLoading: widget.isSyncingPending,
              onPressed: widget.onSyncPending,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadMoreFooter() {
    if (widget.isLoadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: LoadingState(),
      );
    }
    if (widget.loadMoreErrorMessage != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          children: [
            Text(
              widget.loadMoreErrorMessage!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.error, fontSize: 13),
            ),
            const SizedBox(height: 8),
            AppButton(
              text: 'Retry',
              variant: AppButtonVariant.outline,
              onPressed: widget.onLoadMore,
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: AppButton(
        key: const ValueKey<String>('load_more_activities_button'),
        text: 'Load more',
        variant: AppButtonVariant.outline,
        onPressed: widget.onLoadMore,
      ),
    );
  }

  Widget _buildScrollablePlaceholder(Widget child) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: child,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActivitiesList() {
    if (widget.errorMessage != null && widget.activities.isEmpty) {
      return RefreshIndicator(
        color: AppColors.primary,
        onRefresh: widget.onRefresh,
        child: _buildScrollablePlaceholder(
          ErrorState(message: widget.errorMessage!, onRetry: widget.onRefresh),
        ),
      );
    }

    if (widget.activities.isEmpty) {
      return RefreshIndicator(
        color: AppColors.primary,
        onRefresh: widget.onRefresh,
        child: _buildScrollablePlaceholder(
          const EmptyState(
            icon: Icons.directions_run_outlined,
            title: 'No activities tracked yet.',
            subtitle:
                'Record or log your physical workouts using the floating action button below!',
          ),
        ),
      );
    }

    final filteredActivities = ActivitiesTab.filterAndSort(
      activities: widget.activities,
      selectedTypes: _selectedActivityTypes,
      searchQuery: _searchQuery,
      sortOption: _sortOption,
    );

    if (filteredActivities.isEmpty) {
      return RefreshIndicator(
        color: AppColors.primary,
        onRefresh: widget.onRefresh,
        child: _buildScrollablePlaceholder(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const EmptyState(
                icon: Icons.filter_list_off,
                title: 'No matching activities',
                subtitle:
                    'No activities match your current filter. Try adjusting your search or selected types above.',
              ),
              if (widget.hasMore) ...[
                const SizedBox(height: 16),
                _buildLoadMoreFooter(),
              ],
            ],
          ),
        ),
      );
    }

    final showFooter = widget.hasMore;
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: widget.onRefresh,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
        itemCount: filteredActivities.length + (showFooter ? 1 : 0),
        itemBuilder: (context, index) {
          if (showFooter && index == filteredActivities.length) {
            return _buildLoadMoreFooter();
          }

          final activity = filteredActivities[index];
          return ActivityCard(
            activity: activity,
            showBody: true,
            onTap: () => widget.onActivityTap(activity),
            onLongPress: () => _confirmDelete(activity),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (widget.isLoading) {
      return const LoadingState();
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final bottomInset =
            View.maybeOf(context)?.viewInsets.bottom ??
            MediaQuery.viewInsetsOf(context).bottom;
        final isKeyboardOpen = bottomInset > 0;
        final compactForSearch =
            isKeyboardOpen || (_isSearchFocused && constraints.maxHeight < 460);

        return Column(
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: constraints.maxHeight),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!compactForSearch) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
                        child: AppButton(
                          text: 'Start activity',
                          icon: Icons.play_arrow,
                          onPressed: widget.onStartActivity,
                        ),
                      ),
                      if (widget.pendingActivities.isNotEmpty)
                        _buildPendingSyncCard(),
                      if (widget.errorMessage == null ||
                          widget.activities.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
                          child: WeeklySummaryCard(
                            activities: widget.activities,
                          ),
                        ),
                    ],
                    Padding(
                      key: const ValueKey<String>('activity_search_controls'),
                      padding: EdgeInsets.fromLTRB(
                        24,
                        compactForSearch ? 4 : 8,
                        24,
                        0,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SearchField(
                            key: const ValueKey<String>(
                              'activity_search_field',
                            ),
                            controller: _searchController,
                            focusNode: _searchFocusNode,
                            onTapOutside: (_) => _searchFocusNode.unfocus(),
                            onSubmitted: (_) => _searchFocusNode.unfocus(),
                            onChanged: (value) {
                              setState(() => _searchQuery = value);
                            },
                            onClear: _searchQuery.isNotEmpty
                                ? _clearSearch
                                : null,
                            clearButtonKey: const ValueKey<String>(
                              'activity_search_clear_button',
                            ),
                            hintText: 'Search activities by title',
                          ),
                          Align(
                            alignment: Alignment.centerRight,
                            child: Wrap(
                              alignment: WrapAlignment.end,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                ActivitySortDropdown(
                                  selectedOption: _sortOption,
                                  onSelected: (option) {
                                    setState(() => _sortOption = option);
                                  },
                                ),
                                ActivityTypeFilterDropdown(
                                  selectedTypes: _selectedActivityTypes,
                                  onToggle: _toggleActivityTypeFilter,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(child: _buildActivitiesList()),
          ],
        );
      },
    );
  }
}
