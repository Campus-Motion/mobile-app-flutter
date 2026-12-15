import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:mobile_app/widgets/master_container.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/error_messages.dart';
import 'package:mobile_app/services/user_service.dart';
import 'package:mobile_app/services/activity_draft_service.dart';
import 'package:mobile_app/services/activity_service.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/event_service.dart';
import 'package:mobile_app/widgets/error_state.dart';
import 'package:mobile_app/widgets/privacy_policy_dialog.dart';
import 'package:mobile_app/widgets/screen_header.dart';
import 'package:mobile_app/services/organization_service.dart';
import 'package:mobile_app/models/user.dart';
import 'package:mobile_app/models/user_preferences.dart';
import 'package:mobile_app/models/health.dart';

class ProfileSettingsScreen extends StatefulWidget {
  final Future<void> Function(ShareParams params)? shareData;

  const ProfileSettingsScreen({super.key, this.shareData});

  @override
  State<ProfileSettingsScreen> createState() => _ProfileSettingsScreenState();
}

class _ProfileSettingsScreenState extends State<ProfileSettingsScreen> {
  final UserService _userService = UserService();
  UserPreferences? _preferences;
  String? _preferencesError;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    if (!_isLoading) {
      setState(() {
        _isLoading = true;
        _preferencesError = null;
      });
    }
    try {
      final prefs = await _userService.getPreferences();
      if (!mounted) return;
      setState(() {
        _preferences = prefs;
        _preferencesError = null;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _preferences = null;
        _preferencesError = friendlyErrorMessage(
          e,
          action: 'Could not load your preferences',
        );
        _isLoading = false;
      });
    }
  }

  Future<void> _updatePref(UserPreferences newPrefs) async {
    final oldPrefs = _preferences;
    if (oldPrefs == null) return;
    setState(() => _preferences = newPrefs);
    try {
      await _userService.updatePreferences(newPrefs);
    } catch (e) {
      if (!mounted) return;
      setState(() => _preferences = oldPrefs);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to save preferences')),
      );
    }
  }

  Future<_ExportSectionResult<T>> _fetchExportSection<T>(
    Future<T> Function() loader,
  ) async {
    try {
      return _ExportSectionResult.ok(await loader());
    } catch (e) {
      return _ExportSectionResult.failed(e);
    }
  }

  static String _formatSectionList(List<String> sections) {
    if (sections.length == 1) return sections.first;
    if (sections.length == 2) return '${sections[0]} and ${sections[1]}';
    return '${sections.sublist(0, sections.length - 1).join(', ')} and ${sections.last}';
  }

  static Map<String, dynamic> _publicUserExportJson(User user) {
    final map = user.toJson();
    map.remove('email');
    return map;
  }

  void _finishExportFailure(
    List<String> failedSections,
    List<Object> failedErrors,
  ) {
    if (!mounted) return;
    Navigator.pop(context); // Dismiss loading dialog
    final sectionsText = _formatSectionList(failedSections);
    final hint = failedErrors.any(isNetworkError)
        ? 'Check your connection and try again.'
        : 'Please try again.';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Could not load $sectionsText for your data export. $hint',
        ),
        action: SnackBarAction(
          label: 'Retry',
          onPressed: () {
            if (mounted) _exportData();
          },
        ),
      ),
    );
  }

  Future<void> _invokeShare(ShareParams params) async {
    if (widget.shareData != null) {
      await widget.shareData!(params);
    } else {
      await SharePlus.instance.share(params);
    }
  }

  Future<void> _shareExportFile(String jsonString, String fileName) async {
    final bytes = Uint8List.fromList(utf8.encode(jsonString));
    final fileParams = ShareParams(
      files: [
        XFile.fromData(bytes, mimeType: 'application/json', name: fileName),
      ],
      fileNameOverrides: [fileName],
      subject: 'Campus Motion Data Export',
    );
    try {
      await _invokeShare(fileParams);
    } on UnimplementedError {
      await _invokeShare(
        ShareParams(text: jsonString, subject: 'Campus Motion Data Export'),
      );
    } on UnsupportedError {
      await _invokeShare(
        ShareParams(text: jsonString, subject: 'Campus Motion Data Export'),
      );
    }
  }

  Future<void> _exportData() async {
    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      ),
    );

    final failedSections = <String>[];
    final failedErrors = <Object>[];

    void recordFailure(String label, _ExportSectionResult<dynamic> result) {
      if (result.isFailed) {
        failedSections.add(label);
        failedErrors.add(result.error!);
      }
    }

    late final Map<String, dynamic> exportMap;
    late final DateTime exportedAt;

    try {
      final (userResult, prefsResult, healthResult) = await (
        _fetchExportSection(_userService.getMe),
        _fetchExportSection(_userService.getPreferences),
        _fetchExportSection(_userService.getHealth),
      ).wait;

      recordFailure('profile', userResult);
      recordFailure('preferences', prefsResult);
      recordFailure('health data', healthResult);

      final user = userResult.value;
      if (user == null) {
        _finishExportFailure(failedSections, failedErrors);
        return;
      }

      // Capture local workout records before fetching remote activities so an
      // in-flight queue sync cannot move an item between the two snapshots.
      final localWorkoutResult = await _fetchExportSection(
        () => ActivityDraftService().exportLocalData(userId: user.id),
      );
      recordFailure('local workouts', localWorkoutResult);

      final (
        activitiesResult,
        followersResult,
        followingResult,
        joinedEventsResult,
        followedOrgsResult,
        proposalsResult,
      ) = await (
        _fetchExportSection(() => ActivityService().exportActivities()),
        _fetchExportSection(() => _userService.getAllFollowers(user.id)),
        _fetchExportSection(() => _userService.getAllFollowing(user.id)),
        _fetchExportSection(() => EventService().exportJoinedEvents()),
        _fetchExportSection(
          () => OrganizationService().getFollowedOrganizations(),
        ),
        _fetchExportSection(() => OrganizationService().getMyProposals()),
      ).wait;

      recordFailure('activities', activitiesResult);
      recordFailure('followers', followersResult);
      recordFailure('following', followingResult);
      recordFailure('joined events', joinedEventsResult);
      recordFailure('followed organizations', followedOrgsResult);
      recordFailure('organization proposals', proposalsResult);

      if (failedSections.isNotEmpty) {
        _finishExportFailure(failedSections, failedErrors);
        return;
      }

      final localWorkoutData = localWorkoutResult.value!;
      exportedAt = DateTime.now().toUtc();
      exportMap = {
        'exported_at': exportedAt.toIso8601String(),
        'app': 'Campus Motion',
        'user': user.toJson(),
        'preferences': prefsResult.value!.toJson(),
        'health_data': healthResult.value?.toJson(),
        'activities': activitiesResult.value!,
        'workout_draft': localWorkoutData['workout_draft'],
        'pending_activities': localWorkoutData['pending_activities'],
        'record_route': localWorkoutData['record_route'],
        'followers': [
          for (final follower in followersResult.value!)
            _publicUserExportJson(follower),
        ],
        'following': [
          for (final followed in followingResult.value!)
            _publicUserExportJson(followed),
        ],
        'joined_events': joinedEventsResult.value!,
        'followed_organizations': [
          for (final organization in followedOrgsResult.value!)
            organization.toJson(),
        ],
        'organization_proposals': [
          for (final proposal in proposalsResult.value!) proposal.toJson(),
        ],
      };
    } catch (e) {
      if (!mounted) return;
      Navigator.pop(context); // Dismiss loading dialog
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(e, action: 'Could not export your data'),
          ),
        ),
      );
      return;
    }

    final jsonString = const JsonEncoder.withIndent('  ').convert(exportMap);
    final fileName =
        'campus-motion-export-${HealthData.formatDate(exportedAt)}.json';

    if (!mounted) return;
    Navigator.pop(context); // Dismiss loading dialog

    try {
      await _shareExportFile(jsonString, fileName);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(e, action: 'Could not share your data export'),
          ),
        ),
      );
    }
  }

  Future<void> _confirmDeleteHealth() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Request health data deletion'),
        content: const Text(
          'This sends a request to Campus Motion to delete your stored physical and health data (weight, height, and date of birth).',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Request deletion'),
          ),
        ],
      ),
    );

    if (!mounted) return;
    if (confirmed == true) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      );

      try {
        await _userService.deleteHealth();
        if (!mounted) return;
        Navigator.pop(context); // Dismiss loading dialog
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Health data deletion request submitted.'),
          ),
        );
      } catch (e) {
        if (!mounted) return;
        Navigator.pop(context); // Dismiss loading dialog
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(
                e,
                action: 'Could not request health data deletion',
              ),
            ),
          ),
        );
      }
    }
  }

  Future<void> _confirmDeleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(
          'Request account deletion',
          style: TextStyle(color: AppColors.error, fontWeight: FontWeight.bold),
        ),
        content: const Text(
          'This submits an account deletion request to Campus Motion, clears local workout drafts from this device, and signs you out. Your account and data are not erased from our servers immediately.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: AppColors.background,
            ),
            child: const Text('Request deletion'),
          ),
        ],
      ),
    );

    if (!mounted) return;
    if (confirmed == true) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      );

      try {
        bool localErasureFailed = false;
        try {
          await _userService.deleteMe();
        } on LocalDataErasureException {
          localErasureFailed = true;
        }
        await AuthService().logout();

        if (!mounted) return;
        Navigator.pop(context); // Dismiss loading dialog
        final messenger = ScaffoldMessenger.of(context);
        Navigator.pushNamedAndRemoveUntil(
          context,
          AppRoutes.login,
          (route) => false,
        );
        if (localErasureFailed) {
          messenger.showSnackBar(
            SnackBar(
              content: const Text(
                'Account deletion request submitted, but local workout drafts could not be cleared from this device.',
              ),
              action: SnackBarAction(
                label: 'Retry',
                onPressed: () {
                  if (!ApiService().isAuthenticated) {
                    ActivityDraftService().retryPendingErasure();
                  }
                },
              ),
            ),
          );
        } else {
          messenger.showSnackBar(
            const SnackBar(
              content: Text(
                'Account deletion request submitted. Local workout drafts were cleared and you have been signed out.',
              ),
            ),
          );
        }
      } catch (e) {
        if (!mounted) return;
        Navigator.pop(context); // Dismiss loading dialog
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(
                e,
                action: 'Could not request account deletion',
              ),
            ),
          ),
        );
      }
    }
  }

  Future<void> _logout() async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      ),
    );

    await AuthService().logout();

    if (!mounted) return;
    Navigator.pop(context); // Dismiss dialog
    Navigator.pushNamedAndRemoveUntil(
      context,
      AppRoutes.login,
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return MasterContainer(
      padding: EdgeInsets.zero,
      children: [
        const ScreenHeader(title: 'Settings'),

        if (_isLoading)
          const Padding(
            padding: EdgeInsets.all(40.0),
            child: Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            ),
          )
        else ...[
          // Account Section
          _buildSectionHeader('Account'),
          _buildListTile(
            'Change Password',
            Icons.lock_outline,
            () => Navigator.pushNamed(context, AppRoutes.changePassword),
          ),

          // Sport Preferences Section
          _buildSectionHeader('Sport Preferences'),
          if (_preferences != null) ...[
            SwitchListTile(
              title: const Text('Open to Group Activities'),
              value: _preferences!.openToGroups,
              activeThumbColor: AppColors.primary,
              onChanged: (val) =>
                  _updatePref(_preferences!.copyWith(openToGroups: val)),
            ),
            SwitchListTile(
              title: const Text('Open to New Sports'),
              value: _preferences!.openToNewSports,
              activeThumbColor: AppColors.primary,
              onChanged: (val) =>
                  _updatePref(_preferences!.copyWith(openToNewSports: val)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 16.0,
                vertical: 8.0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Max Distance: ${_preferences!.maxDistanceKm.toStringAsFixed(1)} km',
                    style: const TextStyle(fontSize: 16),
                  ),
                  Slider(
                    value: _preferences!.maxDistanceKm,
                    min: 1.0,
                    max: 100.0,
                    activeColor: AppColors.primary,
                    onChanged: (val) {
                      setState(() {
                        _preferences = _preferences!.copyWith(
                          maxDistanceKm: val,
                        );
                      });
                    },
                    onChangeEnd: (val) {
                      _updatePref(_preferences!.copyWith(maxDistanceKm: val));
                    },
                  ),
                ],
              ),
            ),

            // Activity Goal
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 16.0,
                vertical: 8.0,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Primary Goal', style: TextStyle(fontSize: 16)),
                  DropdownButton<String>(
                    value: _preferences!.goal,
                    items: const [
                      DropdownMenuItem(
                        value: 'stay_active',
                        child: Text('Stay Active'),
                      ),
                      DropdownMenuItem(
                        value: 'lose_weight',
                        child: Text('Lose Weight'),
                      ),
                      DropdownMenuItem(
                        value: 'build_muscle',
                        child: Text('Build Muscle'),
                      ),
                      DropdownMenuItem(
                        value: 'improve_endurance',
                        child: Text('Improve Endurance'),
                      ),
                      DropdownMenuItem(
                        value: 'compete',
                        child: Text('Compete'),
                      ),
                      DropdownMenuItem(
                        value: 'have_fun',
                        child: Text('Have Fun'),
                      ),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        _updatePref(_preferences!.copyWith(goal: val));
                      }
                    },
                  ),
                ],
              ),
            ),
          ] else
            ErrorState(
              message:
                  _preferencesError ??
                  'Could not load your preferences. Please try again.',
              onRetry: _loadPreferences,
            ),

          _buildSectionHeader('Clubs'),
          _buildListTile(
            'Add your club',
            Icons.groups_outlined,
            () => Navigator.pushNamed(context, AppRoutes.proposeOrganization),
          ),

          // Privacy & Data Section
          _buildSectionHeader('Privacy & Data'),
          _buildListTile('Privacy Policy', Icons.privacy_tip_outlined, () {
            PrivacyPolicyDialog.show(context);
          }),
          _buildListTile(
            'Export My Data',
            Icons.download_outlined,
            () => _exportData(),
          ),
          _buildListTile(
            'Delete Health Data',
            Icons.delete_outline,
            () => _confirmDeleteHealth(),
          ),
          _buildListTile(
            'Delete Account',
            Icons.no_accounts_outlined,
            () => _confirmDeleteAccount(),
          ),

          if (AuthService().currentUser?.isAdmin ?? false) ...[
            _buildSectionHeader('Administration'),
            _buildListTile(
              'Admin tools',
              Icons.admin_panel_settings_outlined,
              () => Navigator.pushNamed(context, AppRoutes.admin),
            ),
          ],

          const SizedBox(height: 40),

          // Logout Button
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24.0),
            child: SizedBox(
              width: double.infinity,
              height: 55,
              child: ElevatedButton(
                onPressed: _logout,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.red,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                    side: const BorderSide(color: Colors.red),
                  ),
                  elevation: 0,
                ),
                child: const Text(
                  'Log Out',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ),
          const SizedBox(height: 40),
        ],
      ],
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 20, top: 30, bottom: 10),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          title.toUpperCase(),
          style: const TextStyle(
            color: Colors.grey,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.2,
          ),
        ),
      ),
    );
  }

  Widget _buildListTile(String title, IconData icon, VoidCallback onTap) {
    return ListTile(
      leading: Icon(icon, color: Colors.black87),
      title: Text(title),
      trailing: const Icon(
        Icons.arrow_forward_ios,
        size: 16,
        color: Colors.grey,
      ),
      onTap: onTap,
    );
  }
}

class _ExportSectionResult<T> {
  final T? value;
  final Object? error;

  const _ExportSectionResult.ok(this.value) : error = null;
  const _ExportSectionResult.failed(this.error) : value = null;

  bool get isFailed => error != null;
}
