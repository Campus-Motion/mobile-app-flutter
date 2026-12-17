import 'package:flutter/material.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/models/activity.dart';
import 'package:mobile_app/services/activity_draft_service.dart';
import 'package:mobile_app/services/activity_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/error_messages.dart';

/// Screen-layer pagination, offline draft sync, and deletion state for
/// `ActivityIndexScreen`'s personal activities list.
mixin ActivitiesFeedActions<T extends StatefulWidget> on State<T> {
  static const int _activitiesPageSize = 20;

  ActivityService get activityService;
  ActivityDraftService get draftService;
  AuthService get authService;

  List<Activity> myActivities = [];
  List<Activity> pendingActivities = [];
  String? _nextActivitiesCursor;
  bool hasMoreActivities = false;
  bool isLoadingMoreActivities = false;
  String? activitiesErrorMessage;
  String? loadMoreErrorMessage;
  int _activitiesLoadGeneration = 0;
  bool isSyncingPending = false;
  bool isLoadingActivities = true;

  void _showSyncedSnackBar(int syncedCount) {
    final msg = syncedCount == 1
        ? 'Synced 1 pending activity.'
        : 'Synced $syncedCount pending activities.';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> loadActivities() async {
    final loadGen = ++_activitiesLoadGeneration;
    setState(() {
      isLoadingActivities = true;
      activitiesErrorMessage = null;
      loadMoreErrorMessage = null;
      isLoadingMoreActivities = false;
    });

    final userId = authService.currentUser?.id;
    int syncedCount = 0;
    try {
      syncedCount = await draftService.syncPendingActivities(
        activityService.createActivity,
        userId: userId,
      );
    } catch (_) {
      // Pending items remain queued for the next retry.
    }

    if (!mounted || loadGen != _activitiesLoadGeneration) return;

    final pendingFuture = draftService.getPendingActivities(userId: userId);
    try {
      final page = await activityService.getMyActivitiesPage(
        limit: _activitiesPageSize,
      );
      final pending = await pendingFuture;
      if (!mounted || loadGen != _activitiesLoadGeneration) return;
      setState(() {
        myActivities = page.items;
        _nextActivitiesCursor = page.nextCursor;
        hasMoreActivities = page.hasMore;
        pendingActivities = pending;
        activitiesErrorMessage = null;
        isLoadingActivities = false;
      });
      if (syncedCount > 0) _showSyncedSnackBar(syncedCount);
    } catch (_) {
      final pending = await pendingFuture;
      if (!mounted || loadGen != _activitiesLoadGeneration) return;
      const errorMessage =
          'Your activities could not be loaded. Please try again.';
      setState(() {
        pendingActivities = pending;
        activitiesErrorMessage = errorMessage;
        isLoadingActivities = false;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text(errorMessage)));
    }
  }

  Future<void> loadMoreActivities() async {
    final cursor = _nextActivitiesCursor;
    if (isLoadingActivities ||
        isLoadingMoreActivities ||
        !hasMoreActivities ||
        cursor == null) {
      return;
    }

    final loadGen = _activitiesLoadGeneration;
    setState(() {
      isLoadingMoreActivities = true;
      loadMoreErrorMessage = null;
    });

    try {
      final page = await activityService.getMyActivitiesPage(
        limit: _activitiesPageSize,
        cursor: cursor,
      );
      if (!mounted || loadGen != _activitiesLoadGeneration) return;
      final existingIds = myActivities.map((a) => a.id).toSet();
      final newItems = page.items
          .where((a) => !existingIds.contains(a.id))
          .toList();
      setState(() {
        myActivities = [...myActivities, ...newItems];
        _nextActivitiesCursor = page.nextCursor;
        hasMoreActivities = page.hasMore;
        isLoadingMoreActivities = false;
      });
    } catch (_) {
      if (!mounted || loadGen != _activitiesLoadGeneration) return;
      setState(() {
        isLoadingMoreActivities = false;
        loadMoreErrorMessage =
            'Could not load more activities. Please try again.';
      });
    }
  }

  Future<void> syncPendingActivities() async {
    if (isSyncingPending) return;
    setState(() => isSyncingPending = true);

    final userId = authService.currentUser?.id;
    final syncedCount = await draftService.syncPendingActivities(
      activityService.createActivity,
      userId: userId,
    );
    final remaining = await draftService.getPendingActivities(userId: userId);
    if (!mounted) return;

    setState(() {
      pendingActivities = remaining;
      isSyncingPending = false;
    });

    if (syncedCount > 0) {
      _showSyncedSnackBar(syncedCount);
      await loadActivities();
    } else if (remaining.isNotEmpty) {
      final message = draftService.lastSyncHadNonNetworkError
          ? 'One or more pending activities could not be accepted by the server.'
          : 'Still unable to sync pending activities. Check your connection and try again.';
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> deleteActivity(Activity activity) async {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      ),
    );
    try {
      await activityService.deleteActivity(activity.id);
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Activity deleted.')));
      loadActivities();
    } catch (e) {
      if (!mounted) return;
      Navigator.pop(context);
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
