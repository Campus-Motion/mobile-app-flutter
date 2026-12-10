import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mobile_app/constants/activity_types.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/models/activity.dart';
import 'package:mobile_app/models/loop_route.dart';
import 'package:mobile_app/models/planned_route.dart';
import 'package:mobile_app/models/waypoint.dart';
import 'package:mobile_app/models/workout_draft.dart';
import 'package:mobile_app/services/activity_draft_service.dart';
import 'package:mobile_app/services/activity_service.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/error_messages.dart';
import 'package:mobile_app/services/location_service.dart';
import 'package:mobile_app/services/loop_route_service.dart';
import 'package:mobile_app/services/user_service.dart';
import 'package:mobile_app/widgets/activity_card.dart';
import 'package:mobile_app/widgets/app_button.dart';
import 'package:mobile_app/widgets/app_card.dart';
import 'package:mobile_app/widgets/loop_route_card.dart';
import 'package:mobile_app/widgets/master_container.dart';
import 'package:mobile_app/widgets/planned_route_options.dart';
import 'package:mobile_app/widgets/route_map.dart';
import 'package:mobile_app/widgets/section_header.dart';
import 'package:mobile_app/widgets/sport_type_selector.dart';
import 'package:mobile_app/widgets/stat_item.dart';
import 'package:mobile_app/widgets/switch_card.dart';
import 'package:mobile_app/widgets/workout_control_bar.dart';
import 'package:mobile_app/widgets/workout_metrics_panel.dart';

/// Live workout recording screen with sport selection, optional target-distance
/// route suggestions, optional GPS route recording, periodic timer,
/// pause/resume controls, post-workout summary, and exit confirmation while
/// active.
class ActivityRecordScreen extends StatefulWidget {
  final ActivityService? activityService;
  final UserService? userService;
  final LoopRouteService? loopRouteService;
  final ActivityDraftService? draftService;
  final LocationService? locationService;

  const ActivityRecordScreen({
    super.key,
    this.activityService,
    this.userService,
    this.loopRouteService,
    this.draftService,
    this.locationService,
  });

  @override
  State<ActivityRecordScreen> createState() => _ActivityRecordScreenState();
}

class _ActivityRecordScreenState extends State<ActivityRecordScreen> {
  late final ActivityService _activityService =
      widget.activityService ?? ActivityService();
  late final UserService _userService = widget.userService ?? UserService();
  late final LoopRouteService _loopRouteService =
      widget.loopRouteService ?? LoopRouteService();
  late final ActivityDraftService _draftService =
      widget.draftService ?? ActivityDraftService();
  late final LocationService _locationService =
      widget.locationService ?? LocationService();
  final AuthService _authService = AuthService();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();

  WorkoutDraft? _savedDraft;
  String _selectedSport = ActivityType.values.first.key;
  WorkoutStatus _status = WorkoutStatus.idle;
  Duration _elapsed = Duration.zero;
  double _distanceKm = 0.0;
  Timer? _timer;
  Timer? _summarySaveDebounce;

  bool _isLoopMode = false;
  double _targetDistanceKm = LoopRoute.defaultDistanceKm;
  bool _hasEditedTargetDistance = false;

  String _routeDifficulty = 'moderate';
  List<PlannedRoute> _plannedRoutes = const [];
  PlannedRoute? _selectedRoute;
  bool _isPlanningRoutes = false;
  int _routeRequestId = 0;
  bool _hasPlannedRoutes = false;
  String? _routeErrorMessage;

  bool _isSummarizing = false;
  bool _isPublic = false;
  bool _isSaving = false;

  static const String _recordRouteSubtitle =
      'Save the path you take using your phone location';
  static const String _recordingRouteSubtitle = 'Recording your route';
  static const String _notRecordingRouteSubtitle = 'Not recording this workout';
  static const String _waitingForGpsSubtitle =
      'Waiting for GPS, distance estimated';

  /// Seconds without a usable fix after which a recorded stretch falls back
  /// to the estimated distance.
  static const int _gpsGraceSeconds = 30;
  static const String _locationDeniedMessage =
      'Location is disabled for Campus Motion in your phone settings.';

  /// The "Record my route" switch. Off for a user who has never turned it on;
  /// otherwise restored from the last position remembered on this device.
  bool _recordRoute = false;
  bool _isRequestingLocation = false;
  String? _locationMessage;

  /// Whether this user has seen the route recording notice, which is shown
  /// the first time they turn the switch on.
  bool _hasSeenRouteNotice = false;

  /// Set once the user touches the switch, so a slow restore never overrides
  /// their choice.
  bool _hasChangedRecordRoute = false;

  /// Completes once the remembered switch position is restored; Start waits
  /// for it so the first workout of a visit uses the remembered choice.
  late final Future<void> _recordRouteRestore;

  /// True while GPS points drive the distance of the current workout. Turns
  /// false if location is lost, and the distance is then estimated.
  bool _isTrackingRoute = false;

  /// Whether a usable fix arrived since the workout started or resumed, and
  /// the recorded seconds without one. Until the first fix, the distance
  /// falls back to the estimate after [_gpsGraceSeconds], so a workout
  /// without usable fixes (indoors, a laptop) is not saved at 0 km. After a
  /// fix, gaps are standing still: GPS only reports movement over 5 m.
  bool _hasFixSinceResume = false;
  int _secondsWithoutFix = 0;

  bool get _isEstimatingWithoutFix =>
      _isTrackingRoute &&
      !_hasFixSinceResume &&
      _secondsWithoutFix >= _gpsGraceSeconds;
  StreamSubscription<Waypoint>? _positionSubscription;

  /// Points of the current workout in recording order (drawn live by #167).
  /// They stay in memory only; a restored draft has no route.
  final List<Waypoint> _routePoints = [];

  /// Last point of the current unpaused stretch, so the distance never
  /// bridges a pause.
  Waypoint? _lastSegmentPoint;

  double? get _paceMinPerKm {
    if (_distanceKm <= 0 || _elapsed.inSeconds <= 0) {
      return null;
    }
    return (_elapsed.inSeconds / 60.0) / _distanceKm;
  }

  bool get _isOverPlannerLimit =>
      _targetDistanceKm > PlannedRoute.maxDistanceKm;

  /// Only running and walking offer route selection for now. Every other
  /// sport starts as a free workout.
  bool get _supportsRouteSuggestions =>
      _selectedSport == 'run' || _selectedSport == 'walk';

  /// Route recording is not offered for swimming, where GPS does not work
  /// in water, or for Other, which has no meaningful path.
  bool get _supportsRouteRecording =>
      _selectedSport != 'swim' && _selectedSport != 'other';

  /// Route selection needs a picked route before the workout can start.
  bool get _needsRoute => _isLoopMode && _selectedRoute == null;

  double? get _activeLoopTargetKm =>
      _isLoopMode ? _selectedRoute?.lengthKm : null;

  bool get _hasActiveWorkout => _status != WorkoutStatus.idle || _isSummarizing;
  bool get _hasValidSession => ApiService().isAuthenticated;

  @override
  void initState() {
    super.initState();
    _titleController.addListener(_scheduleSummaryDraftSave);
    _notesController.addListener(_scheduleSummaryDraftSave);
    _loadPreferredDistance();
    _loadSavedDraft();
    _recordRouteRestore = _restoreRecordRoute();
  }

  void _scheduleSummaryDraftSave() {
    if (!_isSummarizing || _isSaving || !_hasValidSession) return;
    _summarySaveDebounce?.cancel();
    _summarySaveDebounce = Timer(const Duration(milliseconds: 400), () {
      if (!mounted || !_isSummarizing || _isSaving || !_hasValidSession) return;
      unawaited(_persistDraft());
    });
  }

  Future<void> _loadSavedDraft() async {
    final userId = _authService.currentUser?.id;
    final draft = await _draftService.loadDraft(userId: userId);
    if (!mounted || draft == null || _hasActiveWorkout) return;
    setState(() {
      _savedDraft = draft;
    });
  }

  Future<bool> _persistDraft() {
    if (!_hasValidSession || _isSaving) return Future<bool>.value(false);
    return _draftService.saveDraft(
      WorkoutDraft(
        userId: _authService.currentUser?.id,
        sportType: _selectedSport,
        elapsedSeconds: _elapsed.inSeconds,
        distanceKm: _distanceKm,
        isSummarizing: _isSummarizing,
        title: _titleController.text,
        notes: _notesController.text,
        isPublic: _isPublic,
        savedAt: DateTime.now(),
      ),
    );
  }

  void _restoreDraft(WorkoutDraft draft) {
    setState(() {
      _selectedSport = ActivityType.normalizeKey(draft.sportType);
      _elapsed = draft.elapsed;
      _distanceKm = draft.distanceKm;
      _isSummarizing = draft.isSummarizing;
      _status = WorkoutStatus.paused;
      _isPublic = draft.isPublic;
      _titleController.text = draft.title;
      _notesController.text = draft.notes;
      _savedDraft = null;
      _routePoints.clear();
      _isTrackingRoute = false;
    });
  }

  Future<void> _dismissSavedDraft() async {
    await _draftService.clearDraft();
    if (!mounted) return;
    setState(() {
      _savedDraft = null;
    });
  }

  Future<void> _loadPreferredDistance() async {
    try {
      final prefs = await _userService.getPreferences();
      if (!mounted || _hasEditedTargetDistance) return;
      setState(() {
        _targetDistanceKm = LoopRoute.clampDistanceKm(prefs.maxDistanceKm);
      });
    } catch (e) {
      debugPrint('[ActivityRecordScreen] Failed to load preferences: $e');
    }
  }

  void _handleLoopModeChanged(bool enabled) {
    setState(() {
      _isLoopMode = enabled;
      if (!enabled) {
        _resetPlannedRoutes();
      }
    });
  }

  void _handleTargetDistanceChanged(double value) {
    final rounded = (value * 2).round() / 2.0;
    setState(() {
      _hasEditedTargetDistance = true;
      _targetDistanceKm = LoopRoute.clampDistanceKm(rounded);
      _resetPlannedRoutes();
    });
  }

  void _resetPlannedRoutes() {
    // Drop any search still running: its answer must not come back later.
    _routeRequestId++;
    _isPlanningRoutes = false;
    _plannedRoutes = const [];
    _selectedRoute = null;
    _hasPlannedRoutes = false;
    _routeErrorMessage = null;
  }

  Future<void> _findRoutes() async {
    if (_isPlanningRoutes || _isOverPlannerLimit) return;
    late final int requestId;
    setState(() {
      _hasEditedTargetDistance = true;
      _resetPlannedRoutes();
      _isPlanningRoutes = true;
      requestId = _routeRequestId;
    });
    try {
      final routes = await _loopRouteService.planRoutes(
        distanceKm: _targetDistanceKm,
        difficulty: _routeDifficulty,
      );
      if (!mounted || requestId != _routeRequestId) return;
      setState(() {
        _plannedRoutes = routes;
        _hasPlannedRoutes = true;
        _isPlanningRoutes = false;
      });
    } catch (e) {
      debugPrint('[ActivityRecordScreen] Failed to find routes: $e');
      if (!mounted || requestId != _routeRequestId) return;
      setState(() {
        _isPlanningRoutes = false;
        _routeErrorMessage = 'Could not find routes. Please try again.';
      });
    }
  }

  /// Restores the remembered switch position. A remembered "on" is kept only
  /// while location services and the permission are still on, checked without
  /// asking; otherwise the switch shows off and "off" is remembered.
  Future<void> _restoreRecordRoute() async {
    final userId = _authService.currentUser?.id;
    final generation = _draftService.sessionGeneration;
    final remembered = await _draftService.loadRecordRoute(userId: userId);
    if (!mounted || _hasChangedRecordRoute || remembered == null) return;
    final available = remembered && await _locationService.hasPermission();
    if (!mounted || _hasChangedRecordRoute) return;
    if (remembered && !available) {
      unawaited(
        _draftService.saveRecordRoute(
          userId: userId,
          enabled: false,
          sessionGeneration: generation,
        ),
      );
    }
    // A workout started after a slow check keeps the switch it started with.
    if (_status != WorkoutStatus.idle) return;
    setState(() {
      _hasSeenRouteNotice = true;
      _recordRoute = available;
    });
  }

  Future<void> _handleRecordRouteChanged(bool enabled) async {
    _hasChangedRecordRoute = true;
    final userId = _authService.currentUser?.id;
    final generation = _draftService.sessionGeneration;
    if (!enabled) {
      setState(() {
        _recordRoute = false;
        _locationMessage = null;
      });
      unawaited(
        _draftService.saveRecordRoute(
          userId: userId,
          enabled: false,
          sessionGeneration: generation,
        ),
      );
      return;
    }
    setState(() {
      _isRequestingLocation = true;
      _locationMessage = null;
    });
    if (!_hasSeenRouteNotice) {
      final accepted = await _showRouteNotice();
      if (!mounted) return;
      if (accepted == null) {
        // Closed without an answer: nothing changes and nothing is remembered.
        setState(() {
          _isRequestingLocation = false;
        });
        return;
      }
      _hasSeenRouteNotice = true;
      if (!accepted) {
        setState(() {
          _isRequestingLocation = false;
        });
        unawaited(
          _draftService.saveRecordRoute(
            userId: userId,
            enabled: false,
            sessionGeneration: generation,
          ),
        );
        return;
      }
    }
    final granted = await _locationService.requestPermission();
    if (!mounted) return;
    setState(() {
      _isRequestingLocation = false;
      _recordRoute = granted;
      _locationMessage = granted ? null : _locationDeniedMessage;
    });
    unawaited(
      _draftService.saveRecordRoute(
        userId: userId,
        enabled: granted,
        sessionGeneration: generation,
      ),
    );
  }

  /// Explains route recording before the phone's own permission request.
  /// Returns true for "Turn on", false for "Not now" and null if closed.
  Future<bool?> _showRouteNotice() {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Record your route?'),
        content: const Text(
          'Campus Motion uses your phone location only while a workout is '
          'recording, and saves the path with the activity. The route has '
          'the same visibility as the activity. You can turn this off at any '
          'time.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Not now'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Turn on'),
          ),
        ],
      ),
    );
  }

  /// Starts the workout once the remembered "Record my route" position is
  /// restored, so a quick tap cannot start a workout without its route.
  Future<void> _handleStartPressed() async {
    await _recordRouteRestore.timeout(
      const Duration(seconds: 2),
      onTimeout: () {},
    );
    if (!mounted || _status != WorkoutStatus.idle) return;
    _startWorkout();
  }

  void _startRouteTracking() {
    _stopRouteTracking();
    if (!_isTrackingRoute) return;
    _lastSegmentPoint = null;
    _hasFixSinceResume = false;
    _secondsWithoutFix = 0;
    _positionSubscription = _locationService.positionStream().listen(
      _addRoutePoint,
      onError: (Object e) {
        debugPrint('[ActivityRecordScreen] Location lost: ${e.runtimeType}');
        _loseRouteTracking();
      },
      onDone: _loseRouteTracking,
    );
  }

  void _stopRouteTracking() {
    _positionSubscription?.cancel();
    _positionSubscription = null;
  }

  /// Location was revoked or turned off during the workout: keep the points
  /// already collected and continue with the estimated distance.
  void _loseRouteTracking() {
    _stopRouteTracking();
    if (!mounted) return;
    setState(() {
      _isTrackingRoute = false;
    });
  }

  void _addRoutePoint(Waypoint fix) {
    if (!mounted || _status != WorkoutStatus.recording) return;
    final point = Waypoint(
      id: 0,
      sequenceOrder: _routePoints.length + 1,
      recordedAt: fix.recordedAt,
      latitude: fix.latitude,
      longitude: fix.longitude,
      altitudeM: fix.altitudeM,
    );
    final previous = _lastSegmentPoint;
    setState(() {
      _routePoints.add(point);
      if (previous != null) {
        _distanceKm += Waypoint.trackDistanceKm([previous, point]);
      }
      _lastSegmentPoint = point;
      // The first fix starts the GPS distance; any estimate so far covered
      // the time before it, so nothing is counted twice.
      _hasFixSinceResume = true;
      _secondsWithoutFix = 0;
    });
  }

  /// Uploads the recorded route of a saved activity. Returns false when the
  /// upload fails; the activity stays saved, since saving again would create
  /// a duplicate.
  Future<bool> _uploadRoute(int activityId) async {
    if (_routePoints.isEmpty) return true;
    try {
      await _activityService.addRecordedRoute(activityId, _routePoints);
      return true;
    } catch (e) {
      debugPrint('[ActivityRecordScreen] Failed to upload route: $e');
      return false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _positionSubscription?.cancel();
    _summarySaveDebounce?.cancel();
    _titleController.removeListener(_scheduleSummaryDraftSave);
    _notesController.removeListener(_scheduleSummaryDraftSave);
    if (_hasActiveWorkout && _hasValidSession) {
      unawaited(_persistDraft());
    }
    _titleController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _status != WorkoutStatus.recording) {
        return;
      }
      setState(() {
        _elapsed += const Duration(seconds: 1);
        final estimatedKmPerSecond =
            ActivityCard.getActivitySpeedKmh(_selectedSport) / 3600.0;
        if (!_isTrackingRoute) {
          _distanceKm += estimatedKmPerSecond;
        } else if (!_hasFixSinceResume) {
          _secondsWithoutFix++;
          if (_secondsWithoutFix == _gpsGraceSeconds) {
            // Still no usable fix: count the wait with the estimate too.
            _distanceKm += estimatedKmPerSecond * _gpsGraceSeconds;
          } else if (_secondsWithoutFix > _gpsGraceSeconds) {
            _distanceKm += estimatedKmPerSecond;
          }
        }
      });
      if (_elapsed.inSeconds % 5 == 0) {
        unawaited(_persistDraft());
      }
    });
  }

  void _startWorkout() {
    setState(() {
      _status = WorkoutStatus.recording;
      _elapsed = Duration.zero;
      _distanceKm = 0.0;
      _isSummarizing = false;
      _isPublic = false;
      _isSaving = false;
      _savedDraft = null;
      _routePoints.clear();
      _isTrackingRoute = _recordRoute && _supportsRouteRecording;
    });
    unawaited(_persistDraft());
    _startTimer();
    _startRouteTracking();
  }

  void _pauseWorkout() {
    _timer?.cancel();
    _timer = null;
    _stopRouteTracking();
    setState(() {
      _status = WorkoutStatus.paused;
    });
    unawaited(_persistDraft());
  }

  void _resumeWorkout() {
    setState(() {
      _status = WorkoutStatus.recording;
    });
    _startTimer();
    _startRouteTracking();
  }

  void _resetWorkoutState() {
    _summarySaveDebounce?.cancel();
    _stopRouteTracking();
    setState(() {
      _status = WorkoutStatus.idle;
      _elapsed = Duration.zero;
      _distanceKm = 0.0;
      _isSummarizing = false;
      _isPublic = false;
      _isSaving = false;
      _savedDraft = null;
      _routePoints.clear();
      _isTrackingRoute = false;
    });
  }

  void _discardWorkout() {
    _timer?.cancel();
    _timer = null;
    unawaited(_draftService.clearDraft());
    _resetWorkoutState();
  }

  void _finishWorkout() {
    _timer?.cancel();
    _timer = null;
    _stopRouteTracking();
    setState(() {
      _status = WorkoutStatus.paused;
      _isSummarizing = true;
      _isPublic = false;
      _isSaving = false;
      _titleController.text = ActivityCard.getDefaultActivityTitle(
        _selectedSport,
      );
      _notesController.clear();
    });
    unawaited(_persistDraft());
  }

  Future<void> _saveWorkout() async {
    if (_isSaving) return;

    final trimmedTitle = _titleController.text.trim();
    final title = trimmedTitle.isEmpty
        ? ActivityCard.getDefaultActivityTitle(_selectedSport)
        : trimmedTitle;
    final trimmedNotes = _notesController.text.trim();
    final double durationMinutes = _elapsed.inSeconds < 60
        ? 1.0
        : _elapsed.inSeconds / 60.0;

    _summarySaveDebounce?.cancel();
    setState(() {
      _isSaving = true;
    });

    final activity = Activity(
      id: 0,
      title: title,
      type: _selectedSport,
      userId: _authService.currentUser?.id ?? 0,
      isPublic: _isPublic,
      createdAt: DateTime.now(),
      duration: durationMinutes,
      distanceKm: _distanceKm,
      body: trimmedNotes.isEmpty ? null : trimmedNotes,
    );

    final startGeneration = _draftService.sessionGeneration;

    try {
      final created = await _activityService.createActivity(activity);
      final routeUploaded = await _uploadRoute(created.id);
      // The route upload can outlast the session that saved the workout; a
      // new session's draft must not be cleared by this save.
      if (_draftService.sessionGeneration != startGeneration) {
        if (!mounted) return;
        setState(() {
          _isSaving = false;
        });
        return;
      }
      await _draftService.clearDraft();
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      _resetWorkoutState();
      if (!routeUploaded) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              'Activity saved, but its route could not be uploaded.',
            ),
          ),
        );
      }
      if (Navigator.canPop(context)) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (e is TimeoutException) {
        if (!mounted) return;
        setState(() {
          _isSaving = false;
        });
        if (_draftService.sessionGeneration == startGeneration) {
          unawaited(_persistDraft());
        }
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'The request timed out. Check your activities before retrying.',
            ),
          ),
        );
        return;
      }
      if (isNetworkError(e)) {
        if (!_hasValidSession ||
            _draftService.sessionGeneration != startGeneration) {
          if (!mounted) return;
          setState(() {
            _isSaving = false;
          });
          return;
        }
        final savedDurably = await _draftService.moveDraftToPendingQueue(
          activity,
        );
        if (!savedDurably) {
          if (!mounted) return;
          setState(() {
            _isSaving = false;
          });
          if (_draftService.sessionGeneration == startGeneration) {
            unawaited(_persistDraft());
          }
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Could not save activity locally. Please try again.',
              ),
            ),
          );
          return;
        }
        if (!mounted) return;
        // The offline queue holds the activity only, not its route.
        final hadRoute = _routePoints.isNotEmpty;
        _resetWorkoutState();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              hadRoute
                  ? 'Offline: activity saved locally without its route and '
                        'will sync when you reconnect.'
                  : 'Offline: activity saved locally and will sync when you '
                        'reconnect.',
            ),
          ),
        );
        if (Navigator.canPop(context)) {
          Navigator.of(context).pop(true);
        }
        return;
      }
      if (!mounted) return;
      setState(() {
        _isSaving = false;
      });
      if (_draftService.sessionGeneration == startGeneration) {
        unawaited(_persistDraft());
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not save activity. Please try again.'),
        ),
      );
    }
  }

  Future<void> _confirmDiscardAndExit() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Discard workout?'),
        content: const Text(
          'Are you sure you want to leave? Your active workout will be discarded.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Discard'),
          ),
        ],
      ),
    );

    if (!mounted || confirmed != true) {
      return;
    }

    _discardWorkout();
    if (Navigator.canPop(context)) {
      Navigator.of(context).pop();
    }
  }

  InputDecoration _inputDecoration(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: AppColors.textSecondary),
      filled: true,
      fillColor: AppColors.surfaceLight,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.divider),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.divider),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
      ),
      disabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.divider),
      ),
    );
  }

  Widget _buildSummaryView() {
    final Color accentColor = ActivityCard.getActivityColor(_selectedSport);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          margin: EdgeInsets.zero,
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: StatItem(
                    label: 'Duration',
                    value: WorkoutMetricsPanel.formatDuration(_elapsed),
                    valueColor: accentColor,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Container(
                  width: 1,
                  height: 36,
                  color: AppColors.divider,
                ),
              ),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: StatItem(
                    label: 'Distance',
                    value: WorkoutMetricsPanel.formatDistance(_distanceKm),
                    unit: 'km',
                    valueColor: accentColor,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Container(
                  width: 1,
                  height: 36,
                  color: AppColors.divider,
                ),
              ),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: StatItem(
                    label: 'Avg pace',
                    value: WorkoutMetricsPanel.formatPace(
                      elapsed: _elapsed,
                      distanceKm: _distanceKm,
                      paceMinPerKm: _paceMinPerKm,
                    ),
                    unit: 'min/km',
                    valueColor: accentColor,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        TextFormField(
          key: const ValueKey<String>('workout_title_field'),
          controller: _titleController,
          enabled: !_isSaving,
          decoration: _inputDecoration('Activity title'),
        ),
        const SizedBox(height: 16),
        TextFormField(
          key: const ValueKey<String>('workout_notes_field'),
          controller: _notesController,
          enabled: !_isSaving,
          maxLines: 3,
          decoration: _inputDecoration('Notes (optional)'),
        ),
        const SizedBox(height: 16),
        SwitchCard(
          title: 'Make activity public',
          subtitle: 'Visible to other campus users in their social feeds',
          value: _isPublic,
          onChanged: _isSaving
              ? null
              : (val) {
                  setState(() {
                    _isPublic = val;
                  });
                  unawaited(_persistDraft());
                },
        ),
        const SizedBox(height: 24),
        AppButton(
          text: 'Save activity',
          icon: Icons.check,
          isLoading: _isSaving,
          onPressed: _saveWorkout,
        ),
        const SizedBox(height: 12),
        AppButton(
          text: 'Discard workout',
          icon: Icons.delete_outline,
          variant: AppButtonVariant.danger,
          onPressed: _isSaving ? null : _confirmDiscardAndExit,
        ),
      ],
    );
  }

  Widget _buildDraftBanner(WorkoutDraft draft) {
    final sportLabel = ActivityType.fromKey(draft.sportType).label;
    final formattedDuration = WorkoutMetricsPanel.formatDuration(draft.elapsed);

    return AppCard(
      key: const ValueKey<String>('workout_draft_banner'),
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.restore, color: AppColors.warning, size: 20),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Unfinished workout found',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '$sportLabel - $formattedDuration saved on this device.',
            style: const TextStyle(
              fontSize: 14,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  text: 'Resume',
                  onPressed: () => _restoreDraft(draft),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AppButton(
                  text: 'Discard',
                  variant: AppButtonVariant.outline,
                  onPressed: _dismissSavedDraft,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final workoutRoute = _status != WorkoutStatus.idle && _isLoopMode
        ? _selectedRoute
        : null;

    return PopScope(
      canPop: _status == WorkoutStatus.idle && !_isSummarizing,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || _isSaving) return;
        _confirmDiscardAndExit();
      },
      child: MasterContainer(
        crossAxisAlignment: CrossAxisAlignment.start,
        padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
        children: [
          Row(
            children: [
              IconButton(
                icon: const Icon(
                  Icons.arrow_back_ios,
                  color: AppColors.textPrimary,
                ),
                onPressed: _isSaving ? null : () => Navigator.maybePop(context),
                tooltip: 'Back',
              ),
              const SizedBox(width: 4),
              const Expanded(child: SectionHeader(title: 'Activity Mode')),
            ],
          ),
          const SizedBox(height: 16),
          if (_isSummarizing)
            _buildSummaryView()
          else ...[
            if (_savedDraft != null && !_hasActiveWorkout)
              _buildDraftBanner(_savedDraft!),
            const Text(
              'Choose sport',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            SportTypeSelector(
              selectedType: _selectedSport,
              enabled: _status == WorkoutStatus.idle,
              onSelected: (type) {
                setState(() {
                  _selectedSport = type;
                  if (!_supportsRouteSuggestions) {
                    _isLoopMode = false;
                    _resetPlannedRoutes();
                  }
                });
              },
            ),
            if (_status == WorkoutStatus.idle && _supportsRouteSuggestions) ...[
              const SizedBox(height: 12),
              LoopRouteCard(
                isLoopMode: _isLoopMode,
                targetDistanceKm: _targetDistanceKm,
                isBusy: _isPlanningRoutes,
                onModeChanged: _handleLoopModeChanged,
                onDistanceChanged: _handleTargetDistanceChanged,
                child: PlannedRouteOptions(
                  difficulty: _routeDifficulty,
                  routes: _plannedRoutes,
                  selectedRoute: _selectedRoute,
                  isLoading: _isPlanningRoutes,
                  hasSearched: _hasPlannedRoutes,
                  errorMessage: _routeErrorMessage,
                  onDifficultyChanged: (level) => setState(() {
                    _routeDifficulty = level;
                    _resetPlannedRoutes();
                  }),
                  onFindRoutes: _isOverPlannerLimit ? null : _findRoutes,
                  onSelect: (route) => setState(() => _selectedRoute = route),
                  onClearSelection: () => setState(() => _selectedRoute = null),
                ),
              ),
              if (_needsRoute) ...[
                const SizedBox(height: 8),
                const Text(
                  'Pick a route to start, or switch to Free mode.',
                  key: ValueKey<String>('route_required_hint'),
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ],
            if (workoutRoute != null) ...[
              const SizedBox(height: 12),
              RouteMap(
                key: ValueKey<String>('workout_route_map_${workoutRoute.id}'),
                plannedPath: workoutRoute.latLngPath,
                height: 180,
                interactive: false,
              ),
            ],
            if (_supportsRouteRecording) ...[
              const SizedBox(height: 12),
              SwitchCard(
                key: const ValueKey<String>('record_route_switch'),
                title: 'Record my route',
                subtitle: _status == WorkoutStatus.idle
                    ? (_locationMessage ?? _recordRouteSubtitle)
                    : (_isEstimatingWithoutFix
                          ? _waitingForGpsSubtitle
                          : _isTrackingRoute
                          ? _recordingRouteSubtitle
                          : _notRecordingRouteSubtitle),
                value: _status == WorkoutStatus.idle
                    ? _recordRoute
                    : _isTrackingRoute,
                onChanged:
                    _status == WorkoutStatus.idle && !_isRequestingLocation
                    ? _handleRecordRouteChanged
                    : null,
              ),
            ],
            const SizedBox(height: 12),
            WorkoutMetricsPanel(
              elapsed: _elapsed,
              distanceKm: _distanceKm,
              paceMinPerKm: _paceMinPerKm,
              status: _status,
              sportType: _selectedSport,
              targetDistanceKm: _status == WorkoutStatus.idle
                  ? null
                  : _activeLoopTargetKm,
            ),
            const SizedBox(height: 8),
            WorkoutControlBar(
              status: _status,
              onStart: _needsRoute || _isRequestingLocation
                  ? null
                  : _handleStartPressed,
              onPause: _pauseWorkout,
              onResume: _resumeWorkout,
              onFinish: _finishWorkout,
              onDiscard: _discardWorkout,
            ),
          ],
        ],
      ),
    );
  }
}
