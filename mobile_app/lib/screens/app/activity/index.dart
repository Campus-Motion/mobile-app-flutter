import 'package:flutter/material.dart';
import 'package:file_selector/file_selector.dart';
import 'package:intl/intl.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/constants/activity_types.dart';
import 'package:mobile_app/widgets/activity_card.dart';
import 'package:mobile_app/widgets/activity_sort_dropdown.dart';
import 'package:mobile_app/widgets/activity_type_filter_dropdown.dart';
import 'package:mobile_app/widgets/app_button.dart';
import 'package:mobile_app/widgets/app_card.dart';
import 'package:mobile_app/widgets/empty_state.dart';
import 'package:mobile_app/widgets/error_state.dart';
import 'package:mobile_app/widgets/event_countdown_badge.dart';
import 'package:mobile_app/widgets/event_preview_card.dart';
import 'package:mobile_app/widgets/loading_state.dart';
import 'package:mobile_app/widgets/master_container.dart';
import 'package:mobile_app/widgets/tab_field.dart';
import 'package:mobile_app/widgets/weekly_summary_card.dart';
import 'package:mobile_app/widgets/bottom_bar.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/services/activity_draft_service.dart';
import 'package:mobile_app/services/fit_decoder.dart';
import 'package:mobile_app/services/error_messages.dart';
import 'package:mobile_app/services/event_service.dart';
import 'package:mobile_app/services/activity_service.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/mock_data_service.dart';
import 'package:mobile_app/models/event.dart';
import 'package:mobile_app/models/activity.dart';
import 'package:mobile_app/models/user.dart';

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
  State<ActivityIndexScreen> createState() => _ActivityIndexScreenState();
}

class _ActivityIndexScreenState extends State<ActivityIndexScreen>
    with SingleTickerProviderStateMixin {
  final EventService _eventService = EventService();
  late final ActivityService _activityService =
      widget.activityService ?? ActivityService();
  late final ActivityDraftService _draftService =
      widget.draftService ?? ActivityDraftService();
  final AuthService _authService = AuthService();

  late TabController _tabController;

  static const int _activitiesPageSize = 20;

  List<Activity> _myActivities = [];
  List<Activity> _pendingActivities = [];
  String? _nextActivitiesCursor;
  bool _hasMoreActivities = false;
  bool _isLoadingMoreActivities = false;
  String? _activitiesErrorMessage;
  String? _loadMoreErrorMessage;
  int _activitiesLoadGeneration = 0;
  bool _isSyncingPending = false;
  final Set<String> _selectedActivityTypes = Set<String>.from(
    ActivityType.allKeySet,
  );
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  bool _isSearchFocused = false;
  double _previousViewInsetBottom = 0;
  String _searchQuery = '';
  ActivitySortOption _sortOption = ActivitySortOption.newest;
  List<Event> _enrolledEvents = [];
  List<Event> _discoverEvents = [];
  List<Event> _pastEvents = [];
  Set<int> _participatedPastEventIds = {};
  bool _onlyParticipatedPastEvents = false;

  bool _isLoadingActivities = true;
  bool _isLoadingEvents = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      // Refresh state to show/hide FAB depending on active tab
      setState(() {});
    });
    _searchFocusNode.addListener(_onSearchFocusChanged);
    _loadAllData();
  }

  void _onSearchFocusChanged() {
    if (_isSearchFocused != _searchFocusNode.hasFocus) {
      setState(() {
        _isSearchFocused = _searchFocusNode.hasFocus;
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    if (_previousViewInsetBottom > 0 &&
        bottomInset == 0 &&
        _searchFocusNode.hasFocus) {
      _isSearchFocused = false;
      _searchFocusNode.unfocus();
    }
    _previousViewInsetBottom = bottomInset;
  }

  @override
  void dispose() {
    _searchFocusNode.removeListener(_onSearchFocusChanged);
    _searchFocusNode.dispose();
    _searchController.dispose();
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadAllData() async {
    await Future.wait([_loadActivities(), _loadEventsData()]);
  }

  Future<void> _openRecordActivity() async {
    await Navigator.pushNamed(context, AppRoutes.recordActivity);
    if (!mounted) return;
    _loadActivities();
  }

  void _showSyncedSnackBar(int syncedCount) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          syncedCount == 1
              ? 'Synced 1 pending activity.'
              : 'Synced $syncedCount pending activities.',
        ),
      ),
    );
  }

  Future<void> _loadActivities() async {
    final loadGen = ++_activitiesLoadGeneration;
    setState(() {
      _isLoadingActivities = true;
      _activitiesErrorMessage = null;
      _loadMoreErrorMessage = null;
      _isLoadingMoreActivities = false;
    });

    final userId = _authService.currentUser?.id;
    int syncedCount = 0;
    try {
      syncedCount = await _draftService.syncPendingActivities(
        _activityService.createActivity,
        userId: userId,
      );
    } catch (_) {
      // Pending items remain queued for the next retry.
    }

    if (!mounted || loadGen != _activitiesLoadGeneration) return;

    final pendingFuture = _draftService.getPendingActivities(userId: userId);
    try {
      final page = await _activityService.getMyActivitiesPage(
        limit: _activitiesPageSize,
      );
      final pending = await pendingFuture;
      if (!mounted || loadGen != _activitiesLoadGeneration) return;
      setState(() {
        _myActivities = page.items;
        _nextActivitiesCursor = page.nextCursor;
        _hasMoreActivities = page.hasMore;
        _pendingActivities = pending;
        _activitiesErrorMessage = null;
        _isLoadingActivities = false;
      });
      if (syncedCount > 0) {
        _showSyncedSnackBar(syncedCount);
      }
    } catch (_) {
      final pending = await pendingFuture;
      if (!mounted || loadGen != _activitiesLoadGeneration) return;
      const errorMessage =
          'Your activities could not be loaded. Please try again.';
      setState(() {
        _pendingActivities = pending;
        _activitiesErrorMessage = errorMessage;
        _isLoadingActivities = false;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text(errorMessage)));
    }
  }

  Future<void> _loadMoreActivities() async {
    final cursor = _nextActivitiesCursor;
    if (_isLoadingActivities ||
        _isLoadingMoreActivities ||
        !_hasMoreActivities ||
        cursor == null) {
      return;
    }

    final loadGen = _activitiesLoadGeneration;
    setState(() {
      _isLoadingMoreActivities = true;
      _loadMoreErrorMessage = null;
    });

    try {
      final page = await _activityService.getMyActivitiesPage(
        limit: _activitiesPageSize,
        cursor: cursor,
      );
      if (!mounted || loadGen != _activitiesLoadGeneration) return;
      final existingIds = _myActivities.map((a) => a.id).toSet();
      final newItems = page.items
          .where((a) => !existingIds.contains(a.id))
          .toList();
      setState(() {
        _myActivities = [..._myActivities, ...newItems];
        _nextActivitiesCursor = page.nextCursor;
        _hasMoreActivities = page.hasMore;
        _isLoadingMoreActivities = false;
      });
    } catch (_) {
      if (!mounted || loadGen != _activitiesLoadGeneration) return;
      setState(() {
        _isLoadingMoreActivities = false;
        _loadMoreErrorMessage =
            'Could not load more activities. Please try again.';
      });
    }
  }

  Future<void> _syncPendingActivities() async {
    if (_isSyncingPending) return;
    setState(() {
      _isSyncingPending = true;
    });

    final userId = _authService.currentUser?.id;
    final syncedCount = await _draftService.syncPendingActivities(
      _activityService.createActivity,
      userId: userId,
    );
    final remaining = await _draftService.getPendingActivities(userId: userId);
    if (!mounted) return;

    setState(() {
      _pendingActivities = remaining;
      _isSyncingPending = false;
    });

    if (syncedCount > 0) {
      _showSyncedSnackBar(syncedCount);
      await _loadActivities();
    } else if (remaining.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _draftService.lastSyncHadNonNetworkError
                ? 'One or more pending activities could not be accepted by the server.'
                : 'Still unable to sync pending activities. Check your connection and try again.',
          ),
        ),
      );
    }
  }

  Future<void> _loadEventsData() async {
    setState(() {
      _isLoadingEvents = true;
    });

    try {
      if (_authService.currentUser == null) {
        await _authService.getProfile();
      }
      final currentUserId = _authService.currentUser?.id;
      final currentUsername = _authService.currentUser?.username;
      final now = DateTime.now();
      final events = await _eventService.getEvents(limit: 30);

      final isEnrolledFlags = await Future.wait(
        events.map((event) async {
          try {
            final List<User> participants = await _eventService.getParticipants(
              event.id,
            );
            return participants.any((p) {
              if (p.id != 0 && currentUserId != null && p.id == currentUserId) {
                return true;
              }
              if (currentUsername != null && p.username.isNotEmpty) {
                return p.username.toLowerCase() ==
                    currentUsername.toLowerCase();
              }
              return false;
            });
          } catch (e) {
            debugPrint('Failed to load participants for event ${event.id}: $e');
            return false;
          }
        }),
      );

      final List<Event> enrolled = [];
      final List<Event> discover = [];
      final List<Event> past = [];
      final Set<int> participatedPastIds = {};

      for (int i = 0; i < events.length; i++) {
        final event = events[i];
        final isPast = now.isAfter(event.endTime);
        if (isPast) {
          past.add(event);
          if (isEnrolledFlags[i]) {
            participatedPastIds.add(event.id);
          }
        } else if (isEnrolledFlags[i]) {
          enrolled.add(event);
        } else {
          discover.add(event);
        }
      }

      if (!mounted) return;
      setState(() {
        _enrolledEvents = enrolled;
        _discoverEvents = discover;
        _pastEvents = past;
        _participatedPastEventIds = participatedPastIds;
        _isLoadingEvents = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingEvents = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(e, action: 'Could not load events'),
          ),
        ),
      );
    }
  }

  Future<void> _switchDemoProfile(int userId) async {
    await _authService.switchDemoUser(userId);
    if (!mounted) return;
    setState(() {});
    await _loadAllData();
  }

  Future<void> _joinEvent(int eventId) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      ),
    );

    try {
      await _eventService.joinEvent(eventId);
      if (mounted) {
        Navigator.pop(context); // Dismiss loading dialog
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Successfully joined the event!')),
        );
        _loadEventsData();
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context); // Dismiss loading dialog
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(e, action: 'Could not join the event'),
            ),
          ),
        );
      }
    }
  }

  Future<void> _leaveEvent(int eventId) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      ),
    );

    try {
      await _eventService.leaveEvent(eventId);
      if (mounted) {
        Navigator.pop(context); // Dismiss loading dialog
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('You have left the event.')),
        );
        _loadEventsData();
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context); // Dismiss loading dialog
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(e, action: 'Could not leave the event'),
            ),
          ),
        );
      }
    }
  }

  Future<void> _deleteActivity(int activityId) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      ),
    );

    try {
      await _activityService.deleteActivity(activityId);
      if (mounted) {
        Navigator.pop(context); // Dismiss loading dialog
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Activity deleted.')));
        _loadActivities();
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context); // Dismiss loading dialog
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(e, action: 'Could not delete the activity'),
            ),
          ),
        );
      }
    }
  }

  void _showLogActivityDialog() {
    final formKey = GlobalKey<FormState>();
    final titleController = TextEditingController();

    String selectedType = ActivityType.run.key;
    titleController.text = ActivityCard.getDefaultActivityTitle(selectedType);

    final durationController = TextEditingController();
    final distanceController = TextEditingController();
    bool isPublic = false;
    int? importedActivityId;
    double? importedExactDuration;
    double? importedExactDistanceKm;
    String? importedDurationText;
    String? importedDistanceText;
    bool showSportWarning = false;
    bool isImportingFit = false;
    bool isImportingFitFolder = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
      ),
      builder: (modalContext) {
        return StatefulBuilder(
          builder: (modalContext, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 24,
                right: 24,
                top: 24,
                bottom: MediaQuery.of(modalContext).viewInsets.bottom + 24,
              ),
              child: Form(
                key: formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Log Activity',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 16),

                      // FIT File & FIT Folder Import Buttons
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              icon: isImportingFit
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: AppColors.primary,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.file_upload_outlined,
                                      color: AppColors.primary,
                                      size: 18,
                                    ),
                              label: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  importedActivityId != null
                                      ? 'FIT file imported'
                                      : 'Import a .FIT file',
                                  style: const TextStyle(
                                    color: AppColors.primary,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                side: const BorderSide(
                                  color: AppColors.primary,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                  horizontal: 8,
                                ),
                              ),
                              onPressed:
                                  (isImportingFit || isImportingFitFolder)
                                  ? null
                                  : () async {
                                      try {
                                        final picker =
                                            widget.pickFitFile ??
                                            _activityService.pickFitFile;
                                        final file = await picker();
                                        if (file == null) {
                                          return;
                                        }
                                        if (!modalContext.mounted) return;

                                        setModalState(() {
                                          isImportingFit = true;
                                        });

                                        final bytes = await file.readAsBytes();
                                        final localMeta =
                                            FitDecoder.parseMetadata(bytes);

                                        final activity = await _activityService
                                            .importFitFile(file);

                                        if (!modalContext.mounted) return;

                                        setModalState(() {
                                          isImportingFit = false;
                                          importedActivityId = activity.id;

                                          final activityType =
                                              ActivityType.fromKey(
                                                activity.type,
                                              );
                                          final resolvedActivityType =
                                              activityType != ActivityType.other
                                              ? activityType
                                              : ActivityType.fromKey(
                                                  localMeta.sport,
                                                );

                                          selectedType =
                                              resolvedActivityType.key;

                                          if (activity.title.isNotEmpty &&
                                              activity.title !=
                                                  'Imported FIT activity') {
                                            titleController.text =
                                                activity.title;
                                          } else {
                                            titleController.text =
                                                resolvedActivityType
                                                    .defaultTitle();
                                          }

                                          final dur =
                                              (activity.duration != null &&
                                                  activity.duration! > 0)
                                              ? activity.duration
                                              : localMeta.durationMinutes;
                                          if (dur != null && dur > 0) {
                                            importedExactDuration = dur;
                                            importedDurationText = dur
                                                .round()
                                                .toString();
                                            durationController.text =
                                                importedDurationText!;
                                          }

                                          final dist =
                                              (activity.distanceKm != null &&
                                                  activity.distanceKm! > 0)
                                              ? activity.distanceKm
                                              : localMeta.distanceKm;
                                          if (dist != null && dist > 0) {
                                            importedExactDistanceKm = dist;
                                            importedDistanceText = dist % 1 == 0
                                                ? dist.toInt().toString()
                                                : dist.toStringAsFixed(1);
                                            distanceController.text =
                                                importedDistanceText!;
                                          }

                                          showSportWarning =
                                              resolvedActivityType ==
                                              ActivityType.other;
                                        });
                                      } catch (e) {
                                        if (modalContext.mounted) {
                                          setModalState(() {
                                            isImportingFit = false;
                                          });
                                          ScaffoldMessenger.of(
                                            modalContext,
                                          ).showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                friendlyErrorMessage(
                                                  e,
                                                  action:
                                                      'Could not import the FIT file',
                                                ),
                                              ),
                                            ),
                                          );
                                        }
                                      }
                                    },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              icon: isImportingFitFolder
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: AppColors.primary,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.folder_open_outlined,
                                      color: AppColors.primary,
                                      size: 18,
                                    ),
                              label: const FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  'Import a .FIT folder',
                                  style: TextStyle(
                                    color: AppColors.primary,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                side: const BorderSide(
                                  color: AppColors.primary,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                  horizontal: 8,
                                ),
                              ),
                              onPressed:
                                  (isImportingFit || isImportingFitFolder)
                                  ? null
                                  : () async {
                                      try {
                                        final folderPicker =
                                            widget.pickFitFolder ??
                                            _activityService.pickFitFolder;
                                        final files = await folderPicker();
                                        if (files == null) {
                                          return;
                                        }
                                        if (!modalContext.mounted) return;

                                        final hasAnyFit = files.any(
                                          (f) => ActivityService.isFitFilename(
                                            f.name.isNotEmpty ? f.name : f.path,
                                          ),
                                        );
                                        if (!hasAnyFit) {
                                          ScaffoldMessenger.of(
                                            modalContext,
                                          ).showSnackBar(
                                            const SnackBar(
                                              content: Text(
                                                'No .FIT files found in the selected folder.',
                                              ),
                                            ),
                                          );
                                          return;
                                        }

                                        setModalState(() {
                                          isImportingFitFolder = true;
                                        });

                                        final result = await _activityService
                                            .importFitFolder(
                                              files,
                                              fallbackType: selectedType,
                                              isPublic: isPublic,
                                            );

                                        if (!modalContext.mounted) return;

                                        if (result.importedCount == 0) {
                                          setModalState(() {
                                            isImportingFitFolder = false;
                                          });
                                          ScaffoldMessenger.of(
                                            modalContext,
                                          ).showSnackBar(
                                            const SnackBar(
                                              content: Text(
                                                'Could not import any valid .FIT activity from the selected folder.',
                                              ),
                                            ),
                                          );
                                          return;
                                        }

                                        Navigator.pop(modalContext);
                                        if (!mounted) return;

                                        final count = result.importedCount;
                                        final actLabel = count == 1
                                            ? 'activity'
                                            : 'activities';
                                        final skipped =
                                            result.skippedNonFitCount;
                                        final message = skipped > 0
                                            ? 'Imported $count .FIT $actLabel ($skipped non-.FIT ${skipped == 1 ? 'file' : 'files'} ignored).'
                                            : 'Imported $count .FIT $actLabel successfully!';

                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          SnackBar(content: Text(message)),
                                        );
                                        _loadActivities();
                                      } catch (e) {
                                        if (modalContext.mounted) {
                                          setModalState(() {
                                            isImportingFitFolder = false;
                                          });
                                          ScaffoldMessenger.of(
                                            modalContext,
                                          ).showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                friendlyErrorMessage(
                                                  e,
                                                  action:
                                                      'Could not import the FIT folder',
                                                ),
                                              ),
                                            ),
                                          );
                                        }
                                      }
                                    },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Sport clarification warning if imported without clear sport
                      if (showSportWarning)
                        Container(
                          margin: const EdgeInsets.only(bottom: 16),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.warning.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.warning),
                          ),
                          child: const Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.warning_amber_rounded,
                                color: AppColors.warning,
                                size: 20,
                              ),
                              SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Warning: please specify your sport below. Without a specific discipline, the activity will remain classified as "Other" and will be excluded from all heatmaps.',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: AppColors.textPrimary,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                      // Title Field
                      TextFormField(
                        controller: titleController,
                        decoration: InputDecoration(
                          labelText: 'Activity Name',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Please enter a name';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),

                      // Type Dropdown (canonical ActivityType order)
                      DropdownButtonFormField<String>(
                        initialValue: selectedType,
                        decoration: InputDecoration(
                          labelText: 'Activity Type',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        items: buildActivityTypeDropdownItems(),
                        onChanged: (val) {
                          if (val != null) {
                            setModalState(() {
                              selectedType = val;
                              if (ActivityType.fromKey(val) !=
                                  ActivityType.other) {
                                showSportWarning = false;
                              }
                              if (importedActivityId == null) {
                                titleController.text =
                                    ActivityCard.getDefaultActivityTitle(val);
                              }
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 16),

                      // Duration Input
                      TextFormField(
                        controller: durationController,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: 'Duration (minutes)',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Please enter duration';
                          }
                          if (int.tryParse(value) == null) {
                            return 'Please enter a valid number';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),

                      // Distance Input
                      TextFormField(
                        controller: distanceController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Distance (km)',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        validator: (value) {
                          if (value != null && value.trim().isNotEmpty) {
                            final parsed = double.tryParse(
                              value.trim().replaceAll(',', '.'),
                            );
                            if (parsed == null || parsed < 0) {
                              return 'Please enter a valid distance';
                            }
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),

                      // Public Toggle
                      SwitchListTile(
                        title: const Text('Make Activity Public'),
                        subtitle: const Text(
                          'Visible to other campus users in their social feeds',
                        ),
                        value: isPublic,
                        activeThumbColor: AppColors.primary,
                        onChanged: (val) {
                          setModalState(() {
                            isPublic = val;
                          });
                        },
                      ),
                      const SizedBox(height: 24),

                      // Submit Button
                      SizedBox(
                        width: double.infinity,
                        height: 54,
                        child: ElevatedButton(
                          onPressed: () async {
                            if (formKey.currentState!.validate()) {
                              Navigator.pop(modalContext); // Close bottom sheet

                              showDialog(
                                context: context,
                                barrierDismissible: false,
                                builder: (context) => const Center(
                                  child: CircularProgressIndicator(
                                    color: AppColors.primary,
                                  ),
                                ),
                              );

                              try {
                                final durText = durationController.text.trim();
                                final parsedDur = double.parse(
                                  durText.replaceAll(',', '.'),
                                );
                                final distText = distanceController.text.trim();
                                final distKm = distText.isNotEmpty
                                    ? double.tryParse(
                                        distText.replaceAll(',', '.'),
                                      )
                                    : null;

                                if (importedActivityId != null) {
                                  final effectiveDuration =
                                      (importedExactDuration != null &&
                                          durText == importedDurationText)
                                      ? importedExactDuration!
                                      : parsedDur;
                                  final effectiveDistanceKm =
                                      (importedExactDistanceKm != null &&
                                          distText == importedDistanceText)
                                      ? importedExactDistanceKm
                                      : distKm;
                                  await _activityService.updateActivity(
                                    importedActivityId!,
                                    <String, dynamic>{
                                      'title': titleController.text,
                                      'type': selectedType,
                                      'is_public': isPublic,
                                      'duration': effectiveDuration,
                                      'distance_km': ?effectiveDistanceKm,
                                    },
                                  );
                                } else {
                                  final activity = Activity(
                                    id: 0,
                                    title: titleController.text,
                                    type: selectedType,
                                    userId: _authService.currentUser?.id ?? 0,
                                    isPublic: isPublic,
                                    createdAt: DateTime.now(),
                                    duration: parsedDur,
                                    distanceKm: distKm,
                                  );
                                  await _activityService.createActivity(
                                    activity,
                                  );
                                }

                                if (!mounted) return;
                                Navigator.pop(
                                  context,
                                ); // Dismiss loading spinner
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Activity logged successfully!',
                                    ),
                                  ),
                                );
                                _loadActivities();
                              } catch (e) {
                                if (!mounted) return;
                                Navigator.pop(
                                  context,
                                ); // Dismiss loading spinner
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      friendlyErrorMessage(
                                        e,
                                        action: 'Could not log the activity',
                                      ),
                                    ),
                                  ),
                                );
                              }
                            }
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primaryDark,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Text(
                            'Save Activity',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: MasterContainer(
        scrollable: false,
        useSafeArea: false,
        padding: EdgeInsets.zero,
        backgroundColor: AppColors.surfaceWarm,
        bottomNavigationBar: const CampusMotionBottomBar(currentIndex: 1),
        onRefresh: _loadAllData,
        floatingActionButton: _tabController.index == 0
            ? FloatingActionButton(
                backgroundColor: AppColors.primaryDark,
                onPressed: _showLogActivityDialog,
                child: const Icon(Icons.add, color: Colors.white),
              )
            : null,
        children: [
          TabField(
            title: 'Activity Hub',
            bottom: TabBar(
              controller: _tabController,
              indicatorColor: TabField.tabBarIndicatorColor,
              indicatorWeight: 3,
              dividerColor: Colors.transparent,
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
                  Expanded(
                    child: ChoiceChip(
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('Organizer (Robin.Doe)'),
                      ),
                      selected: MockDataService().currentMockUserId == 1,
                      selectedColor: AppColors.primaryLight,
                      labelStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: MockDataService().currentMockUserId == 1
                            ? AppColors.primary
                            : AppColors.textPrimary,
                      ),
                      onSelected: (_) => _switchDemoProfile(1),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ChoiceChip(
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('Participant (Camille.B)'),
                      ),
                      selected: MockDataService().currentMockUserId == 2,
                      selectedColor: AppColors.primaryLight,
                      labelStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: MockDataService().currentMockUserId == 2
                            ? AppColors.primary
                            : AppColors.textPrimary,
                      ),
                      onSelected: (_) => _switchDemoProfile(2),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],

          // TabBarView Content
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _isLoadingActivities
                    ? const LoadingState()
                    : _buildActivitiesTab(),
                _isLoadingEvents
                    ? const Center(
                        child: CircularProgressIndicator(
                          color: AppColors.primary,
                        ),
                      )
                    : _buildEventsTab(),
                _buildTrailTab(),
              ],
            ),
          ),
        ],
      ),
    );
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

  Widget _buildPendingSyncCard() {
    final count = _pendingActivities.length;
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
              isLoading: _isSyncingPending,
              onPressed: _syncPendingActivities,
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // TAB 1: MY PERSONAL ACTIVITIES FEED
  // ==========================================
  Widget _buildActivitiesTab() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isKeyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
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
                          onPressed: _openRecordActivity,
                        ),
                      ),
                      if (_pendingActivities.isNotEmpty)
                        _buildPendingSyncCard(),
                      if (_activitiesErrorMessage == null ||
                          _myActivities.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
                          child: WeeklySummaryCard(activities: _myActivities),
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
                          TextField(
                            key: const ValueKey<String>(
                              'activity_search_field',
                            ),
                            controller: _searchController,
                            focusNode: _searchFocusNode,
                            onTapOutside: (_) => _searchFocusNode.unfocus(),
                            onSubmitted: (_) => _searchFocusNode.unfocus(),
                            onChanged: (value) {
                              setState(() {
                                _searchQuery = value;
                              });
                            },
                            textInputAction: TextInputAction.search,
                            style: const TextStyle(
                              fontSize: 14,
                              color: AppColors.textPrimary,
                            ),
                            decoration: InputDecoration(
                              hintText: 'Search activities by title',
                              hintStyle: const TextStyle(
                                fontSize: 13,
                                color: AppColors.textMuted,
                              ),
                              prefixIcon: const Icon(
                                Icons.search,
                                size: 18,
                                color: AppColors.textMuted,
                              ),
                              prefixIconConstraints: const BoxConstraints(
                                minWidth: 40,
                                minHeight: 48,
                              ),
                              suffixIcon: _searchQuery.isNotEmpty
                                  ? IconButton(
                                      key: const ValueKey<String>(
                                        'activity_search_clear_button',
                                      ),
                                      tooltip: 'Clear search',
                                      icon: const Icon(
                                        Icons.close,
                                        size: 18,
                                        color: AppColors.textMuted,
                                      ),
                                      onPressed: () {
                                        _searchController.clear();
                                        _searchFocusNode.unfocus();
                                        setState(() {
                                          _searchQuery = '';
                                          _isSearchFocused = false;
                                        });
                                      },
                                    )
                                  : null,
                              suffixIconConstraints: const BoxConstraints(
                                minWidth: 48,
                                minHeight: 48,
                              ),
                              isDense: true,
                              filled: true,
                              fillColor: AppColors.surfaceLight,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 12,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(
                                  color: AppColors.divider,
                                ),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(
                                  color: AppColors.divider,
                                ),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(
                                  color: AppColors.primaryDark,
                                  width: 1.5,
                                ),
                              ),
                            ),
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
                                    setState(() {
                                      _sortOption = option;
                                    });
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

  Widget _buildLoadMoreFooter() {
    if (_isLoadingMoreActivities) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: LoadingState(),
      );
    }
    if (_loadMoreErrorMessage != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          children: [
            Text(
              _loadMoreErrorMessage!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.error, fontSize: 13),
            ),
            const SizedBox(height: 8),
            AppButton(
              text: 'Retry',
              variant: AppButtonVariant.outline,
              onPressed: _loadMoreActivities,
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
        onPressed: _loadMoreActivities,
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
    if (_activitiesErrorMessage != null && _myActivities.isEmpty) {
      return RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _loadActivities,
        child: _buildScrollablePlaceholder(
          ErrorState(
            message: _activitiesErrorMessage!,
            onRetry: _loadActivities,
          ),
        ),
      );
    }

    if (_myActivities.isEmpty) {
      return RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _loadActivities,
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

    final filteredActivities = ActivityIndexScreen.filterAndSortActivities(
      activities: _myActivities,
      selectedTypes: _selectedActivityTypes,
      searchQuery: _searchQuery,
      sortOption: _sortOption,
    );

    if (filteredActivities.isEmpty) {
      return RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _loadActivities,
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
              if (_hasMoreActivities) ...[
                const SizedBox(height: 16),
                _buildLoadMoreFooter(),
              ],
            ],
          ),
        ),
      );
    }

    final showFooter = _hasMoreActivities;
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _loadActivities,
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
            onTap: () async {
              await Navigator.pushNamed(
                context,
                AppRoutes.activityDetails,
                arguments: activity,
              );
              if (!mounted) return;
              _loadActivities();
            },
            onLongPress: () {
              showDialog(
                context: context,
                builder: (dialogContext) => AlertDialog(
                  title: const Text('Delete Activity'),
                  content: Text(
                    'Are you sure you want to delete "${activity.title}"?',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      child: const Text('Cancel'),
                    ),
                    TextButton(
                      onPressed: () {
                        Navigator.pop(dialogContext);
                        _deleteActivity(activity.id);
                      },
                      child: const Text(
                        'Delete',
                        style: TextStyle(color: AppColors.error),
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  // ==========================================
  // TAB 2: EVENTS (GROUP ACTIVITIES)
  // ==========================================
  Widget _buildEventsTab() {
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 20),
      children: [
        // My Enrolled Activities Section
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 24.0),
          child: Text(
            'My Enrolled Group Events',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(height: 15),

        if (_enrolledEvents.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 24.0, vertical: 10.0),
            child: Text(
              'You haven\'t joined any group events yet. Join some below!',
              style: TextStyle(color: Colors.grey, fontSize: 14),
            ),
          )
        else
          SizedBox(
            height: 140, // Height for the horizontal scroller
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _enrolledEvents.length,
              itemBuilder: (context, index) {
                final event = _enrolledEvents[index];
                final formattedTime = DateFormat(
                  'MMM d, HH:mm',
                ).format(event.startTime);
                final countdownLabel = EventPreviewCard.formatRelativeCountdown(
                  event.startTime,
                );
                return _buildEnrolledCard(
                  event.id,
                  event.title,
                  formattedTime,
                  _getEventIcon(event.title),
                  _getEventColor(event.title),
                  countdownLabel: countdownLabel,
                );
              },
            ),
          ),

        const SizedBox(height: 35),

        // Upcoming Events Section
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 24.0),
          child: Text(
            'Discover Upcoming Group Events',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(height: 15),

        if (_discoverEvents.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 24.0, vertical: 20.0),
            child: Center(
              child: Text(
                'No new upcoming events available.',
                style: TextStyle(color: Colors.grey, fontSize: 16),
              ),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24.0),
            child: Column(
              children: _discoverEvents.map((event) {
                final formattedDate = DateFormat(
                  'EEEE, MMM d, yyyy',
                ).format(event.startTime);
                final location = event.distanceM != null
                    ? 'Distance: ${(event.distanceM! / 1000).toStringAsFixed(1)} km'
                    : 'Campus Trail';
                return _buildUpcomingEventCard(
                  id: event.id,
                  title: event.title,
                  date: formattedDate,
                  location: location,
                  spotsLeft: event.participantCount,
                  countdownLabel: EventPreviewCard.formatRelativeCountdown(
                    event.startTime,
                  ),
                );
              }).toList(),
            ),
          ),

        if (_pastEvents.isNotEmpty) ...[
          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Expanded(
                  child: Text(
                    'Past Group Events',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () {
                    setState(() {
                      _onlyParticipatedPastEvents =
                          !_onlyParticipatedPastEvents;
                    });
                  },
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 24,
                        height: 24,
                        child: Checkbox(
                          value: _onlyParticipatedPastEvents,
                          activeColor: AppColors.primary,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          onChanged: (val) {
                            setState(() {
                              _onlyParticipatedPastEvents = val ?? false;
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Text(
                        'Participated only',
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 15),
          Builder(
            builder: (context) {
              final displayedPastEvents = _onlyParticipatedPastEvents
                  ? _pastEvents
                        .where((e) => _participatedPastEventIds.contains(e.id))
                        .toList()
                  : _pastEvents;
              if (displayedPastEvents.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: 24.0,
                    vertical: 12.0,
                  ),
                  child: Text(
                    'No participated past events found.',
                    style: TextStyle(color: Colors.grey, fontSize: 14),
                  ),
                );
              }
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24.0),
                child: Column(
                  children: displayedPastEvents.map((event) {
                    final formattedDate = DateFormat(
                      'EEEE, MMM d, yyyy',
                    ).format(event.startTime);
                    final location = event.distanceM != null
                        ? 'Distance: ${(event.distanceM! / 1000).toStringAsFixed(1)} km'
                        : 'Campus Trail';
                    return _buildUpcomingEventCard(
                      id: event.id,
                      title: event.title,
                      date: formattedDate,
                      location: location,
                      spotsLeft: event.participantCount,
                      isPast: true,
                    );
                  }).toList(),
                ),
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _buildEnrolledCard(
    int id,
    String title,
    String time,
    IconData icon,
    Color color, {
    String? countdownLabel,
  }) {
    return GestureDetector(
      onTap: () async {
        await Navigator.pushNamed(
          context,
          AppRoutes.eventDetails,
          arguments: id,
        );
        if (!mounted) return;
        _loadAllData();
      },
      onLongPress: () {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Leave Event'),
            content: Text('Are you sure you want to leave "$title"?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () {
                  Navigator.pop(context);
                  _leaveEvent(id);
                },
                child: const Text('Leave', style: TextStyle(color: Colors.red)),
              ),
            ],
          ),
        );
      },
      child: Container(
        width: 160,
        margin: const EdgeInsets.symmetric(horizontal: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.3), width: 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: countdownLabel != null
                        ? EventCountdownBadge(label: countdownLabel)
                        : Icon(icon, color: color, size: 24),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  style: IconButton.styleFrom(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const Icon(
                    Icons.cancel,
                    color: AppColors.textSecondary,
                    size: 18,
                  ),
                  onPressed: () => _leaveEvent(id),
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
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        height: 1.2,
                        color: AppColors.textPrimary,
                      ),
                      maxLines: maxLines,
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 4),
            Text(
              time,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
                height: 1.2,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openEventDetails(int id) async {
    await Navigator.pushNamed(context, AppRoutes.eventDetails, arguments: id);
    if (!mounted) return;
    _loadAllData();
  }

  Widget _buildUpcomingEventCard({
    required int id,
    required String title,
    required String date,
    required String location,
    required int spotsLeft,
    bool isPast = false,
    String? countdownLabel,
  }) {
    return GestureDetector(
      onTap: () => _openEventDetails(id),
      child: Container(
        margin: const EdgeInsets.only(bottom: 20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 15,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 120,
              decoration: const BoxDecoration(
                color: Colors.blueGrey,
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: Stack(
                children: [
                  const Center(
                    child: Icon(Icons.event, color: Colors.white54, size: 40),
                  ),
                  if (countdownLabel != null)
                    Positioned(
                      top: 12,
                      left: 12,
                      right: 12,
                      child: Align(
                        alignment: Alignment.topRight,
                        child: EventCountdownBadge(label: countdownLabel),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          date,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.primary,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '$spotsLeft joined',
                        style: const TextStyle(
                          color: AppColors.primary,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(
                        Icons.location_on,
                        size: 16,
                        color: Colors.grey,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        location,
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 45,
                    child: ElevatedButton(
                      onPressed: () =>
                          isPast ? _openEventDetails(id) : _joinEvent(id),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryDark,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        isPast ? 'View Details' : 'Join Event',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _getEventIcon(String title) {
    final t = title.toLowerCase();
    if (t.contains('basketball')) {
      return Icons.sports_basketball;
    }
    if (t.contains('yoga') || t.contains('meditation')) {
      return Icons.self_improvement;
    }
    if (t.contains('tennis')) {
      return Icons.sports_tennis;
    }
    if (t.contains('run') || t.contains('marathon') || t.contains('jog')) {
      return Icons.directions_run;
    }
    if (t.contains('cycle') || t.contains('bike') || t.contains('cycling')) {
      return Icons.pedal_bike;
    }
    if (t.contains('walk')) {
      return Icons.directions_walk;
    }
    if (t.contains('volleyball')) {
      return Icons.sports_volleyball;
    }
    if (t.contains('soccer') || t.contains('football')) {
      return Icons.sports_soccer;
    }
    return Icons.sports_score;
  }

  Color _getEventColor(String title) {
    final t = title.toLowerCase();
    if (t.contains('basketball')) return Colors.orange;
    if (t.contains('yoga')) return Colors.teal;
    if (t.contains('tennis')) return Colors.green;
    if (t.contains('run')) return AppColors.activityRun;
    if (t.contains('cycle')) return AppColors.activityCycle;
    if (t.contains('walk')) return AppColors.activityWalk;
    if (t.contains('volleyball')) return Colors.purple;
    return AppColors.primary;
  }

  // ==========================================
  // TAB 3: CONNECTED TRAIL
  // ==========================================
  Widget _buildTrailTab() {
    return const EmptyState(
      icon: Icons.map_outlined,
      title: 'Connected trail coming soon',
      subtitle: 'The connected campus trail is not available yet.',
    );
  }
}
