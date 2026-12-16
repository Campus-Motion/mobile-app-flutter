import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:intl/intl.dart';
import 'package:mobile_app/widgets/section_header.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/widgets/activity_card.dart';
import 'package:mobile_app/widgets/app_button.dart';
import 'package:mobile_app/widgets/master_container.dart';
import 'package:mobile_app/widgets/tab_field.dart';
import 'package:mobile_app/widgets/personal_milestones_card.dart';
import 'package:mobile_app/widgets/bottom_bar.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/user_service.dart';
import 'package:mobile_app/services/activity_service.dart';
import 'package:mobile_app/models/user.dart';
import 'package:mobile_app/models/activity.dart';
import 'package:mobile_app/models/user_preferences.dart';

class ProfileIndexScreen extends StatefulWidget {
  const ProfileIndexScreen({super.key});

  @override
  State<ProfileIndexScreen> createState() => _ProfileIndexScreenState();
}

class _ProfileIndexScreenState extends State<ProfileIndexScreen> {
  final AuthService _authService = AuthService();
  final UserService _userService = UserService();
  final ActivityService _activityService = ActivityService();

  User? _user;
  UserPreferences? _preferences;
  List<Activity> _activities = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadProfileData();
  }

  Future<void> _loadProfileData() async {
    setState(() {
      _isLoading = true;
    });

    try {
      final user = await _authService.getProfile();
      UserPreferences? prefs;
      try {
        prefs = await _userService.getPreferences();
      } catch (_) {
        prefs = UserPreferences.empty();
      }

      final activitiesPage = await _activityService.getMyActivitiesPage(
        limit: 50,
      );

      if (!mounted) return;
      setState(() {
        _user = user;
        _preferences = prefs;
        _activities = activitiesPage.items;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not load profile data. Please try again.'),
        ),
      );
    }
  }

  void _shareProfile() {
    final username = _user?.username ?? 'a Campus Motion member';
    SharePlus.instance.share(
      ShareParams(
        text:
            'Check out $username\'s Campus Motion profile! Join me and track your campus activities.',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final username = _user?.username ?? 'Forrest Gump';
    final role = _user?.role ?? 'user';
    final formattedRole = role[0].toUpperCase() + role.substring(1);

    // Build bio based on preferences
    String bioText = "No preferences set yet.";
    if (_preferences != null && _preferences!.preferredSports.isNotEmpty) {
      final sports = _preferences!.preferredSports.join(', ');
      final intensity = _preferences!.intensity;
      final level = _preferences!.level;
      bioText = "${level.toUpperCase()} • Prefers: $sports ($intensity)";
    }

    const onField = AppColors.onPrimary;
    final navRow = Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        OutlinedButton.icon(
          onPressed: () =>
              Navigator.pushNamed(context, AppRoutes.editProfile).then((_) {
                if (mounted) _loadProfileData();
              }),
          icon: Icon(Icons.edit, size: 16, color: onField),
          label: Text('Edit', style: TextStyle(color: onField)),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(48, 48),
            side: BorderSide(width: 1, color: onField),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
          ),
        ),
        // The logo gives way first on narrow screens.
        Flexible(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Semantics(
                label: 'Campus Motion',
                image: true,
                child: Image.asset(
                  'assets/images/logo_peach.png',
                  height: 36,
                  color: onField,
                  colorBlendMode: BlendMode.srcIn,
                  excludeFromSemantics: true,
                ),
              ),
            ),
          ),
        ),
        Row(
          children: [
            IconButton(
              icon: const Icon(Icons.ios_share),
              tooltip: 'Share profile',
              onPressed: _shareProfile,
              color: onField,
            ),
            IconButton(
              icon: const Icon(Icons.settings),
              tooltip: 'Settings',
              onPressed: () =>
                  Navigator.pushNamed(context, AppRoutes.settings).then((_) {
                    if (mounted) _loadProfileData();
                  }),
              color: onField,
            ),
          ],
        ),
      ],
    );

    return MasterContainer(
      padding: EdgeInsets.zero,
      useSafeArea: false,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      backgroundColor: AppColors.surfaceWarm,
      bottomNavigationBar: const CampusMotionBottomBar(currentIndex: 3),
      onRefresh: _loadProfileData,
      children: [
        TabField(
          leading: _isLoading
              ? navRow
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    navRow,
                    const SizedBox(height: 20),
                    CircleAvatar(
                      backgroundImage: _user?.photoUrl != null
                          ? NetworkImage(_user!.fullPhotoUrl!)
                          : const AssetImage('assets/images/splash-icon.png')
                                as ImageProvider,
                      radius: 40,
                      backgroundColor: AppColors.primaryLight,
                    ),
                  ],
                ),
          title: _isLoading ? null : username,
          child: _isLoading
              ? null
              : Text(
                  '$formattedRole Member • Campus Motion',
                  style: TextStyle(
                    color: onField,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 40),
          child: Column(
            children: [
              if (_isLoading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 100.0),
                  child: Center(
                    child: CircularProgressIndicator(color: AppColors.primary),
                  ),
                )
              else ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 10,
                  ),
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: AppColors.cardBackground,
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Text(
                    bioText,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontStyle: FontStyle.italic,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),

                const SizedBox(height: 32),

                AppButton(
                  text: 'My Heatmaps & Statistics',
                  icon: Icons.map_outlined,
                  variant: AppButtonVariant.outline,
                  onPressed: () async {
                    await Navigator.pushNamed(context, AppRoutes.heatmaps);
                    if (!mounted) return;
                    _loadProfileData();
                  },
                ),

                if (_activities.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: PersonalMilestonesCard(activities: _activities),
                  ),
                ],

                const SizedBox(height: 32),

                // Recent Activities
                const SectionHeader(title: 'Recent Activities'),
                const SizedBox(height: 15),

                if (_activities.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 30.0),
                    child: Center(
                      child: Column(
                        children: [
                          Icon(
                            Icons.directions_run_outlined,
                            size: 48,
                            color: AppColors.textMuted,
                          ),
                          SizedBox(height: 10),
                          Text(
                            'No activities tracked yet.',
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  ..._activities.take(5).map((activity) {
                    final formattedDate = DateFormat(
                      'MMM d, yyyy',
                    ).format(activity.effectiveDate);
                    return _buildActivityCard(
                      icon: ActivityCard.getActivityIcon(activity.type),
                      title: activity.title,
                      date: formattedDate,
                      distance: ActivityCard.getActivityDistanceString(
                        activity,
                      ),
                      duration: ActivityCard.getActivityDurationString(
                        activity.duration,
                      ),
                    );
                  }),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildActivityCard({
    required IconData icon,
    required String title,
    required String date,
    required String distance,
    required String duration,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 15),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadow,
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: AppColors.primary),
          ),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  date,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                distance,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                duration,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
