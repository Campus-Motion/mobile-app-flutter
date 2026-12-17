import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/models/activity.dart';
import 'package:mobile_app/models/event.dart';
import 'package:mobile_app/screens/app/activity/activities_feed_actions.dart';
import 'package:mobile_app/screens/app/activity/log_activity_actions.dart';
import 'package:mobile_app/services/activity_draft_service.dart';
import 'package:mobile_app/services/activity_service.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/error_messages.dart';
import 'package:mobile_app/services/event_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';
import 'package:mobile_app/widgets/activities_tab.dart';
import 'package:mobile_app/widgets/activity_events_tab.dart';
import 'package:mobile_app/widgets/activity_sort_dropdown.dart';
import 'package:mobile_app/widgets/bottom_bar.dart';
import 'package:mobile_app/widgets/connected_trail_tab.dart';
import 'package:mobile_app/widgets/master_container.dart';
import 'package:mobile_app/widgets/tab_field.dart';

export 'package:mobile_app/widgets/activity_sort_dropdown.dart'
    show ActivitySortOption;

class ActivityIndexScreen extends StatefulWidget {
  final Future<XFile?> Function()? pickFitFile;
  final Future<List<XFile>?> Function()? pickFitFolder;
  final ActivityService? activityService;
  final ActivityDraftService? draftService;

  const ActivityIndexScreen({
    super.key,
    this.pickFitFile,
    this.pickFitFolder,
    this.activityService,
    this.draftService,
  });

  /// Filters [activities] by [selectedTypes] and case-insensitive title
  /// [searchQuery], then sorts a new list according to [sortOption].
  static List<Activity> filterAndSortActivities({
    required List<Activity> activities,
    required Set<String> selectedTypes,
    required String searchQuery,
    required ActivitySortOption sortOption,
  }) => ActivitiesTab.filterAndSort(
    activities: activities,
    selectedTypes: selectedTypes,
    searchQuery: searchQuery,
    sortOption: sortOption,
  );

  @override
  State<ActivityIndexScreen> createState() => _ActivityIndexScreenState();
}

class _ActivityIndexScreenState extends State<ActivityIndexScreen>
    with
        SingleTickerProviderStateMixin,
        ActivitiesFeedActions,
        LogActivityActions {
  final EventService _eventService = EventService();
  @override
  late final ActivityService activityService =
      widget.activityService ?? ActivityService();
  @override
  late final ActivityDraftService draftService =
      widget.draftService ?? ActivityDraftService();
  @override
  final AuthService authService = AuthService();

  @override
  Future<XFile?> Function()? get pickFitFileOverride => widget.pickFitFile;
  @override
  Future<List<XFile>?> Function()? get pickFitFolderOverride =>
      widget.pickFitFolder;

  late final TabController _tabController;

  List<Event> _upcomingJoinedEvents = [];
  List<Event> _pastJoinedEvents = [];
  bool _isLoadingEvents = true;
  String? _eventsError;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this)
      ..addListener(() => setState(() {}));
    _loadAllData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  void reloadActivities() => loadActivities();

  Future<void> _loadAllData() async {
    await Future.wait([loadActivities(), _loadEventsData()]);
  }

  Future<void> _loadEventsData() async {
    setState(() => _isLoadingEvents = true);
    try {
      final now = DateTime.now();
      final joined = await _eventService.getJoinedEvents();
      if (!mounted) return;
      setState(() {
        _upcomingJoinedEvents = joined
            .where((e) => !now.isAfter(e.endTime))
            .toList();
        _pastJoinedEvents = joined
            .where((e) => now.isAfter(e.endTime))
            .toList()
            .reversed
            .toList();
        _isLoadingEvents = false;
        _eventsError = null;
      });
    } catch (e) {
      if (!mounted) return;
      final message = friendlyErrorMessage(e, action: 'Could not load events');
      setState(() {
        _isLoadingEvents = false;
        _eventsError = message;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _switchDemoProfile(int userId) async {
    await authService.switchDemoUser(userId);
    if (!mounted) return;
    setState(() {});
    await _loadAllData();
  }

  Future<void> _openAndReload(
    String route, {
    Object? arguments,
    required Future<void> Function() reload,
  }) async {
    await Navigator.pushNamed(context, route, arguments: arguments);
    if (!mounted) return;
    await reload();
  }

  Widget _buildDemoRoleChip(int userId, String label) {
    final selected = MockDataService().currentMockUserId == userId;
    return Expanded(
      child: ChoiceChip(
        label: FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
        selected: selected,
        selectedColor: AppColors.primaryLight,
        labelStyle: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: selected ? AppColors.primary : AppColors.textPrimary,
        ),
        onSelected: (_) => _switchDemoProfile(userId),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MasterContainer(
      scrollable: false,
      useSafeArea: false,
      padding: EdgeInsets.zero,
      backgroundColor: AppColors.surfaceWarm,
      bottomNavigationBar: const CampusMotionBottomBar(currentIndex: 1),
      onRefresh: _loadAllData,
      floatingActionButton: _tabController.index == 0
          ? FloatingActionButton(
              backgroundColor: AppColors.primaryDark,
              onPressed: showLogActivitySheet,
              child: const Icon(Icons.add, color: AppColors.cardBackground),
            )
          : null,
      children: [
        TabField(
          title: 'Activity Hub',
          bottom: TabBar(
            controller: _tabController,
            indicatorColor: TabField.tabBarIndicatorColor,
            indicatorWeight: 3,
            dividerColor: AppColors.transparent,
            // Narrow label padding keeps "Connected Trail" on one line.
            labelPadding: const EdgeInsets.symmetric(horizontal: 4),
            labelColor: TabField.tabBarLabelColor,
            unselectedLabelColor: TabField.tabBarLabelColor,
            labelStyle: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 14,
            ),
            unselectedLabelStyle: const TextStyle(
              fontWeight: FontWeight.w500,
              fontSize: 14,
            ),
            tabs: const [
              Tab(text: 'Activities'),
              Tab(text: 'Events'),
              Tab(text: 'Connected Trail'),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (ApiService.mockMode) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              children: [
                const Text(
                  'Demo role:',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(width: 8),
                _buildDemoRoleChip(1, 'Organizer (Robin.Doe)'),
                const SizedBox(width: 8),
                _buildDemoRoleChip(2, 'Participant (Camille.B)'),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              ActivitiesTab(
                activities: myActivities,
                pendingActivities: pendingActivities,
                isLoading: isLoadingActivities,
                errorMessage: activitiesErrorMessage,
                hasMore: hasMoreActivities,
                isLoadingMore: isLoadingMoreActivities,
                loadMoreErrorMessage: loadMoreErrorMessage,
                isSyncingPending: isSyncingPending,
                onRefresh: loadActivities,
                onStartActivity: () => _openAndReload(
                  AppRoutes.recordActivity,
                  reload: loadActivities,
                ),
                onSyncPending: syncPendingActivities,
                onLoadMore: loadMoreActivities,
                onActivityTap: (activity) => _openAndReload(
                  AppRoutes.activityDetails,
                  arguments: activity,
                  reload: loadActivities,
                ),
                onDeleteActivity: deleteActivity,
              ),
              ActivityEventsTab(
                isLoading: _isLoadingEvents,
                errorMessage: _eventsError,
                upcomingEvents: _upcomingJoinedEvents,
                pastEvents: _pastJoinedEvents,
                onRetry: _loadEventsData,
                onEventTap: (id) => _openAndReload(
                  AppRoutes.eventDetails,
                  arguments: id,
                  reload: _loadAllData,
                ),
                onFindEvents: () =>
                    _openAndReload(AppRoutes.feed, reload: _loadEventsData),
              ),
              const ConnectedTrailTab(),
            ],
          ),
        ),
      ],
    );
  }
}
