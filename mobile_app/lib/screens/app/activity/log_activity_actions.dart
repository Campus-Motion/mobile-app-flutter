import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:mobile_app/constants/activity_types.dart';
import 'package:mobile_app/models/activity.dart';
import 'package:mobile_app/services/activity_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/error_messages.dart';
import 'package:mobile_app/services/fit_decoder.dart';
import 'package:mobile_app/widgets/log_activity_sheet.dart';

/// Screen-layer `.FIT` import and manual activity logging actions for
/// `ActivityIndexScreen`.
mixin LogActivityActions<T extends StatefulWidget> on State<T> {
  ActivityService get activityService;
  AuthService get authService;
  Future<XFile?> Function()? get pickFitFileOverride;
  Future<List<XFile>?> Function()? get pickFitFolderOverride;
  void reloadActivities();

  Future<ImportedFitActivity?> _importFitFileForSheet() async {
    try {
      final picker = pickFitFileOverride ?? activityService.pickFitFile;
      final file = await picker();
      if (file == null) return null;

      final bytes = await file.readAsBytes();
      final localMeta = FitDecoder.parseMetadata(bytes);
      final activity = await activityService.importFitFile(file);

      final activityType = ActivityType.fromKey(activity.type);
      final resolvedType = activityType != ActivityType.other
          ? activityType
          : ActivityType.fromKey(localMeta.sport);
      final dur = (activity.duration != null && activity.duration! > 0)
          ? activity.duration
          : localMeta.durationMinutes;
      final dist = (activity.distanceKm != null && activity.distanceKm! > 0)
          ? activity.distanceKm
          : localMeta.distanceKm;

      return ImportedFitActivity(
        activityId: activity.id,
        type: resolvedType.key,
        title: activity.title,
        durationMinutes: dur,
        distanceKm: dist,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(e, action: 'Could not import the FIT file'),
            ),
          ),
        );
      }
      return null;
    }
  }

  Future<bool> _importFitFolderForSheet(
    String fallbackType,
    bool isPublic,
  ) async {
    try {
      final folderPicker =
          pickFitFolderOverride ?? activityService.pickFitFolder;
      final files = await folderPicker();
      if (files == null) return false;

      final hasAnyFit = files.any(
        (f) =>
            ActivityService.isFitFilename(f.name.isNotEmpty ? f.name : f.path),
      );
      if (!hasAnyFit) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('No .FIT files found in the selected folder.'),
            ),
          );
        }
        return false;
      }

      final result = await activityService.importFitFolder(
        files,
        fallbackType: fallbackType,
        isPublic: isPublic,
      );

      if (!mounted) return false;

      if (result.importedCount == 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not import any valid .FIT activity from the selected folder.',
            ),
          ),
        );
        return false;
      }

      final count = result.importedCount;
      final actLabel = count == 1 ? 'activity' : 'activities';
      final skipped = result.skippedNonFitCount;
      final message = skipped > 0
          ? 'Imported $count .FIT $actLabel ($skipped non-.FIT ${skipped == 1 ? 'file' : 'files'} ignored).'
          : 'Imported $count .FIT $actLabel successfully!';

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
      reloadActivities();
      return true;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(
                e,
                action: 'Could not import the FIT folder',
              ),
            ),
          ),
        );
      }
      return false;
    }
  }

  Future<bool> _submitLoggedActivity(LogActivitySubmission submission) async {
    try {
      if (submission.importedActivityId != null) {
        await activityService
            .updateActivity(submission.importedActivityId!, <String, dynamic>{
              'title': submission.title,
              'type': submission.type,
              'is_public': submission.isPublic,
              'duration': submission.durationMinutes,
              'distance_km': ?submission.distanceKm,
            });
      } else {
        final activity = Activity(
          id: 0,
          title: submission.title,
          type: submission.type,
          userId: authService.currentUser?.id ?? 0,
          isPublic: submission.isPublic,
          createdAt: DateTime.now(),
          duration: submission.durationMinutes,
          distanceKm: submission.distanceKm,
        );
        await activityService.createActivity(activity);
      }

      if (!mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Activity logged successfully!')),
      );
      reloadActivities();
      return true;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(e, action: 'Could not log the activity'),
            ),
          ),
        );
      }
      return false;
    }
  }

  void showLogActivitySheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
      ),
      builder: (_) => LogActivitySheet(
        onImportFitFile: _importFitFileForSheet,
        onImportFitFolder: _importFitFolderForSheet,
        onSubmit: _submitLoggedActivity,
      ),
    );
  }
}
