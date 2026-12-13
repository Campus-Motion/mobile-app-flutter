import 'package:flutter/material.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/models/user.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/user_service.dart';
import 'package:mobile_app/widgets/app_button.dart';
import 'package:mobile_app/widgets/app_card.dart';
import 'package:mobile_app/widgets/empty_state.dart';
import 'package:mobile_app/widgets/error_state.dart';
import 'package:mobile_app/widgets/loading_state.dart';
import 'package:mobile_app/widgets/master_container.dart';
import 'package:mobile_app/widgets/user_list_tile.dart';

enum _ProfileState { loading, loaded, notFound, error }

/// Displays another member's public profile with a one-tap Follow / Unfollow
/// button.
class UserProfileScreen extends StatefulWidget {
  final int? userId;

  const UserProfileScreen({super.key, required this.userId});

  @override
  State<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends State<UserProfileScreen> {
  final UserService _userService = UserService();
  final AuthService _authService = AuthService();

  _ProfileState _state = _ProfileState.loading;
  User? _user;

  /// Null when the current following status could not be loaded.
  bool? _isFollowing;
  bool _isRequestInFlight = false;
  bool _isFollowLoading = false;
  bool _followChanged = false;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<bool?> _fetchIsFollowing(int targetId) async {
    try {
      final currentUser =
          _authService.currentUser ?? await _authService.getProfile();
      if (currentUser == null) return null;
      final following = await _userService.getAllFollowing(currentUser.id);
      return following.any((u) => u.id == targetId);
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadProfile() async {
    if (_isRequestInFlight || _isFollowLoading) return;
    final targetId = widget.userId;
    if (targetId == null || targetId <= 0) {
      setState(() => _state = _ProfileState.notFound);
      return;
    }

    _isRequestInFlight = true;
    setState(() => _state = _ProfileState.loading);

    try {
      final results = await Future.wait<Object?>([
        _userService.getUser(targetId),
        _fetchIsFollowing(targetId),
      ]);
      if (!mounted) return;
      setState(() {
        _user = results[0] as User;
        _isFollowing = results[1] as bool?;
        _state = _ProfileState.loaded;
      });
    } on UserNotFoundException {
      if (!mounted) return;
      setState(() {
        _user = null;
        _state = _ProfileState.notFound;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _user = null;
        _state = _ProfileState.error;
      });
    } finally {
      _isRequestInFlight = false;
    }
  }

  Future<void> _refreshFollowStatus() async {
    final user = _user;
    if (user == null || _isFollowLoading || _isRequestInFlight) return;
    setState(() => _isFollowLoading = true);

    final following = await _fetchIsFollowing(user.id);
    if (!mounted) return;
    setState(() {
      _isFollowing = following;
      if (following != null) _followChanged = true;
      _isFollowLoading = false;
    });
  }

  Future<void> _toggleFollow() async {
    final user = _user;
    final wasFollowing = _isFollowing;
    if (user == null ||
        wasFollowing == null ||
        _isFollowLoading ||
        _isRequestInFlight) {
      return;
    }
    setState(() => _isFollowLoading = true);

    try {
      if (wasFollowing) {
        await _userService.unfollowUser(user.id);
      } else {
        await _userService.followUser(user.id);
      }
      if (!mounted) return;
      setState(() {
        _isFollowing = !wasFollowing;
        _followChanged = true;
        _isFollowLoading = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            wasFollowing
                ? 'Unfollowed ${user.username}'
                : 'Following ${user.username}',
          ),
        ),
      );
    } catch (_) {
      final reconciled = await _fetchIsFollowing(user.id);
      if (!mounted) return;
      setState(() {
        _isFollowing = reconciled;
        if (reconciled != wasFollowing) _followChanged = true;
        _isFollowLoading = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not update follow status. Please try again.'),
        ),
      );
    }
  }

  void _handleBack() {
    if (_isFollowLoading) return;
    if (Navigator.canPop(context)) {
      Navigator.pop(context, _followChanged);
    } else {
      Navigator.pushReplacementNamed(context, AppRoutes.dashboard);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_followChanged && !_isFollowLoading,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: MasterContainer(
        onRefresh: _loadProfile,
        children: [
          Row(
            children: [
              IconButton(
                icon: const Icon(
                  Icons.arrow_back,
                  color: AppColors.textPrimary,
                ),
                tooltip: 'Back',
                onPressed: _isFollowLoading ? null : _handleBack,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Member profile',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          switch (_state) {
            _ProfileState.loading => const LoadingState(height: 240),
            _ProfileState.notFound => Column(
              children: [
                const EmptyState(
                  icon: Icons.person_off_outlined,
                  title: 'Member not found',
                  subtitle:
                      'This profile link may be invalid or the member no longer exists.',
                ),
                const SizedBox(height: 16),
                AppButton(
                  text: 'Go back',
                  variant: AppButtonVariant.outline,
                  onPressed: _handleBack,
                  width: 180,
                ),
              ],
            ),
            _ProfileState.error => ErrorState(
              message: 'Could not load this profile. Please try again.',
              onRetry: _loadProfile,
            ),
            _ProfileState.loaded => _buildProfileCard(_user!),
          },
        ],
      ),
    );
  }

  Widget _buildProfileCard(User user) {
    return AppCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          CircleAvatar(
            backgroundImage: UserListTile.avatarImage(user),
            onBackgroundImageError: (_, _) {},
            radius: 48,
            backgroundColor: AppColors.surfaceLight,
          ),
          const SizedBox(height: 16),
          Text(
            user.username,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.primaryLight,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.person_outline,
                  size: 16,
                  color: AppColors.primaryDark,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    '${user.formattedRole} • Campus Motion',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primaryDark,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          if (_isFollowing == null) ...[
            const Text(
              'Could not check follow status.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
            AppButton(
              text: 'Retry',
              icon: Icons.refresh,
              variant: AppButtonVariant.outline,
              isLoading: _isFollowLoading,
              onPressed: _refreshFollowStatus,
            ),
          ] else
            AppButton(
              text: _isFollowing! ? 'Unfollow' : 'Follow',
              icon: _isFollowing!
                  ? Icons.person_remove_outlined
                  : Icons.person_add_outlined,
              variant: _isFollowing!
                  ? AppButtonVariant.outline
                  : AppButtonVariant.primary,
              isLoading: _isFollowLoading,
              onPressed: _toggleFollow,
            ),
        ],
      ),
    );
  }
}
