import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/screens/app/organizations/clubs_tab.dart';
import 'package:mobile_app/widgets/app_card.dart';
import 'package:mobile_app/widgets/follow_button.dart';
import 'package:mobile_app/widgets/search_field.dart';
import 'package:mobile_app/widgets/tab_field.dart';
import 'package:mobile_app/screens/app/feed/events_feed_view.dart';
import 'package:mobile_app/widgets/empty_state.dart';
import 'package:mobile_app/widgets/error_state.dart';
import 'package:mobile_app/widgets/loading_state.dart';
import 'package:mobile_app/widgets/master_container.dart';
import 'package:mobile_app/widgets/bottom_bar.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/services/user_service.dart';
import 'package:mobile_app/services/auth_service.dart';
import 'package:mobile_app/services/error_messages.dart';
import 'package:mobile_app/models/user.dart';
import 'package:mobile_app/widgets/user_list_tile.dart';

class SocialIndexScreen extends StatefulWidget {
  const SocialIndexScreen({super.key});

  @override
  State<SocialIndexScreen> createState() => _SocialIndexScreenState();
}

class _SocialIndexScreenState extends State<SocialIndexScreen> {
  final UserService _userService = UserService();
  final AuthService _authService = AuthService();

  List<User> _followers = [];
  List<User> _following = [];
  bool _isLoading = true;
  String? _loadError;
  int _loadGeneration = 0;
  Future<void>? _activeLoad;
  final Set<int> _pendingFollowUserIds = {};

  // Local filter state for Following and Followers tabs
  final TextEditingController _followingFilterController =
      TextEditingController();
  final TextEditingController _followersFilterController =
      TextEditingController();
  String _followingFilterQuery = '';
  String _followersFilterQuery = '';

  // Find people state
  static const int _minSearchLength = 2;
  final TextEditingController _searchController = TextEditingController();
  Timer? _searchDebounce;
  String _searchQuery = '';
  List<User> _searchResults = [];
  bool _isSearching = false;
  bool _searchFailed = false;

  @override
  void initState() {
    super.initState();
    _loadSocialData();
  }

  Future<void> _loadSocialData({bool showLoading = true}) async {
    final generation = ++_loadGeneration;
    if (showLoading) {
      setState(() {
        _isLoading = true;
        _loadError = null;
      });
    }

    final loadFuture = _fetchSocialData(generation);
    _activeLoad = loadFuture;
    await loadFuture;
    while (mounted && _activeLoad != null && _activeLoad != loadFuture) {
      final next = _activeLoad!;
      await next;
      if (next == _activeLoad) break;
    }
  }

  Future<void> _fetchSocialData(int generation) async {
    try {
      final currentUserId = _authService.currentUser?.id;
      if (currentUserId != null) {
        final results = await Future.wait([
          _userService.getAllFollowers(currentUserId),
          _userService.getAllFollowing(currentUserId),
        ]);

        if (!mounted || generation != _loadGeneration) return;
        setState(() {
          _followers = results[0];
          _following = results[1];
          if (_followers.isEmpty && _followersFilterQuery.isNotEmpty) {
            _followersFilterController.clear();
            _followersFilterQuery = '';
          }
          if (_following.isEmpty && _followingFilterQuery.isNotEmpty) {
            _followingFilterController.clear();
            _followingFilterQuery = '';
          }
          _loadError = null;
          _isLoading = false;
        });
      } else {
        if (!mounted || generation != _loadGeneration) return;
        setState(() {
          _loadError = null;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _isLoading = false;
        _loadError = friendlyErrorMessage(
          e,
          action: 'Could not load social connections',
        );
      });
    }
  }

  /// Waits for a pause in typing so one request is sent, not one per key.
  void _onSearchChanged(String text) {
    _searchDebounce?.cancel();
    final query = text.trim();
    if (query.length < _minSearchLength) {
      setState(() {
        _searchQuery = query;
        _searchResults = [];
        _isSearching = false;
        _searchFailed = false;
      });
      return;
    }
    _searchDebounce = Timer(
      const Duration(milliseconds: 300),
      () => _searchUsers(query),
    );
  }

  Future<void> _searchUsers(String query) async {
    setState(() {
      _searchQuery = query;
      _isSearching = true;
      _searchFailed = false;
    });

    try {
      final results = await _userService.searchUsers(query);
      // Ignore a response that arrives after the user changed the query.
      if (!mounted || query != _searchQuery) return;
      setState(() {
        _searchResults = results;
        _isSearching = false;
      });
    } catch (_) {
      if (!mounted || query != _searchQuery) return;
      setState(() {
        _searchFailed = true;
        _isSearching = false;
      });
    }
  }

  Future<void> _toggleFollowUser(User user, bool isFollowing) async {
    if (_pendingFollowUserIds.contains(user.id)) return;
    setState(() {
      _pendingFollowUserIds.add(user.id);
    });

    try {
      if (isFollowing) {
        await _userService.unfollowUser(user.id);
      } else {
        await _userService.followUser(user.id);
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isFollowing
                ? 'Unfollowed ${user.username}'
                : 'Followed ${user.username}!',
          ),
        ),
      );
      await _loadSocialData(
        showLoading: false,
      ); // Refresh followers/following lists
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(
              e,
              action: isFollowing
                  ? 'Could not unfollow ${user.username}'
                  : 'Could not follow ${user.username}',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _pendingFollowUserIds.remove(user.id);
        });
      }
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _followingFilterController.dispose();
    _followersFilterController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isKeyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;

    return DefaultTabController(
      length: 5,
      child: MasterContainer(
        scrollable: false,
        useSafeArea: false,
        padding: EdgeInsets.zero,
        backgroundColor: AppColors.surfaceWarm,
        bottomNavigationBar: const CampusMotionBottomBar(currentIndex: 2),
        onRefresh: _loadSocialData,
        children: [
          TabField(
            // The title gives way to the keyboard on the search tab.
            title: isKeyboardOpen ? null : 'Social Feed',
            // Five tabs do not fit a phone width, so the bar scrolls.
            bottom: const TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              // Lines the first label up with the title; the bar scrolls
              // edge to edge.
              padding: EdgeInsets.symmetric(horizontal: 12),
              labelPadding: EdgeInsets.symmetric(horizontal: 12),
              indicatorColor: TabField.tabBarIndicatorColor,
              indicatorWeight: 3,
              dividerColor: AppColors.transparent,
              labelColor: TabField.tabBarLabelColor,
              unselectedLabelColor: TabField.tabBarLabelColor,
              labelStyle: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
              unselectedLabelStyle: TextStyle(
                fontWeight: FontWeight.w500,
                fontSize: 14,
              ),
              tabs: [
                Tab(text: 'Feed'),
                Tab(text: 'Following'),
                Tab(text: 'Followers'),
                Tab(text: 'Find people'),
                Tab(text: 'Clubs'),
              ],
            ),
          ),

          // TabBarView Content
          Expanded(
            child: TabBarView(
              children: [
                Builder(
                  builder: (tabContext) => EventsFeedView(
                    // Opens the Clubs tab, the last of the five.
                    onBrowseClubs: () =>
                        DefaultTabController.of(tabContext).animateTo(4),
                  ),
                ),
                _buildUserList(_following, isFollowingTab: true),
                _buildUserList(_followers, isFollowingTab: false),
                _buildSearchTab(),
                const ClubsTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openUserProfile(User user) async {
    final changed = await Navigator.pushNamed(
      context,
      AppRoutes.userProfilePath(user.id),
    );
    if (!mounted) return;
    if (changed == true) {
      _loadSocialData();
    }
  }

  InputDecoration _buildSearchInputDecoration({
    required String hintText,
    Widget? suffixIcon,
    EdgeInsetsGeometry contentPadding = const EdgeInsets.symmetric(
      horizontal: 16,
      vertical: 14,
    ),
  }) {
    return InputDecoration(
      hintText: hintText,
      prefixIcon: const Icon(Icons.search, color: AppColors.textSecondary),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: AppColors.surfaceLight,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
      ),
      contentPadding: contentPadding,
    );
  }

  Widget _buildScrollablePlaceholder(Widget child) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: constraints.maxWidth,
            minHeight: constraints.maxHeight,
          ),
          child: child,
        ),
      ),
    );
  }

  Widget _buildUserList(List<User> users, {required bool isFollowingTab}) {
    if (_isLoading) {
      return const LoadingState();
    }

    if (_loadError != null) {
      return ErrorState(message: _loadError!, onRetry: _loadSocialData);
    }

    if (users.isEmpty) {
      return EmptyState(
        icon: Icons.people_outline,
        title: isFollowingTab
            ? 'You are not following anyone yet.'
            : 'You do not have any followers yet.',
      );
    }

    final controller = isFollowingTab
        ? _followingFilterController
        : _followersFilterController;
    final rawQuery = isFollowingTab
        ? _followingFilterQuery
        : _followersFilterQuery;
    final normalizedQuery = rawQuery.trim().toLowerCase();
    final filteredUsers = normalizedQuery.isEmpty
        ? users
        : users
              .where(
                (user) => user.username.toLowerCase().contains(normalizedQuery),
              )
              .toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
          child: TextField(
            controller: controller,
            autocorrect: false,
            textInputAction: TextInputAction.search,
            onChanged: (value) {
              setState(() {
                if (isFollowingTab) {
                  _followingFilterQuery = value;
                } else {
                  _followersFilterQuery = value;
                }
              });
            },
            decoration: _buildSearchInputDecoration(
              hintText: 'Filter by username',
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 12,
              ),
              suffixIcon: rawQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(
                        Icons.clear,
                        color: AppColors.textSecondary,
                      ),
                      tooltip: 'Clear search',
                      onPressed: () {
                        controller.clear();
                        setState(() {
                          if (isFollowingTab) {
                            _followingFilterQuery = '';
                          } else {
                            _followersFilterQuery = '';
                          }
                        });
                      },
                    )
                  : null,
            ),
          ),
        ),
        Expanded(
          child: filteredUsers.isEmpty
              ? _buildScrollablePlaceholder(
                  const EmptyState(
                    icon: Icons.search_off_outlined,
                    title: 'No matching users',
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
                  itemCount: filteredUsers.length,
                  itemBuilder: (context, index) {
                    final user = filteredUsers[index];
                    return UserListTile(
                      user: user,
                      onTap: () => _openUserProfile(user),
                      trailing: _buildFollowButton(user),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildFollowButton(User user) {
    final isFollowing = _following.any((u) => u.id == user.id);
    final isPending = _pendingFollowUserIds.contains(user.id);

    return FollowButton(
      isFollowing: isFollowing,
      followingLabel: 'Unfollow',
      isPending: isPending,
      pendingSemanticsLabel: isFollowing
          ? 'Unfollowing ${user.username}'
          : 'Following ${user.username}',
      onPressed: () => _toggleFollowUser(user, isFollowing),
    );
  }

  Future<void> _copyUsername(String username) async {
    await Clipboard.setData(ClipboardData(text: username));
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(
      const SnackBar(content: Text('Username copied to clipboard')),
    );
  }

  Widget _buildUsernameCard(String username) {
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      border: Border.all(color: AppColors.divider),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.primaryLight,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.badge_outlined,
              color: AppColors.primaryDark,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Your username',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  username,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => _copyUsername(username),
            icon: const Icon(Icons.copy_outlined, color: AppColors.primaryDark),
            tooltip: 'Copy username',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchTab() {
    final currentUsername = _authService.currentUser?.username;

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
      child: Column(
        children: [
          if (currentUsername != null && currentUsername.isNotEmpty)
            _buildUsernameCard(currentUsername),
          SearchField(
            controller: _searchController,
            onChanged: _onSearchChanged,
            hintText: 'Search by username',
          ),
          Expanded(child: _buildSearchResults()),
        ],
      ),
    );
  }

  Widget _buildSearchResults() {
    if (_searchQuery.length < _minSearchLength) {
      return _buildScrollablePlaceholder(
        const EmptyState(
          icon: Icons.person_search_outlined,
          title: 'Find people',
          subtitle: 'Type at least 2 letters of a username.',
        ),
      );
    }
    if (_isSearching) return const LoadingState();
    if (_searchFailed) {
      return _buildScrollablePlaceholder(
        ErrorState(
          message: 'Search is unavailable right now.',
          onRetry: () => _searchUsers(_searchQuery),
        ),
      );
    }
    if (_searchResults.isEmpty) {
      return _buildScrollablePlaceholder(
        EmptyState(
          icon: Icons.person_off_outlined,
          title: 'No members match "$_searchQuery"',
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 20),
      itemCount: _searchResults.length,
      itemBuilder: (context, index) {
        final user = _searchResults[index];
        return UserListTile(
          user: user,
          onTap: () => _openUserProfile(user),
          trailing: _buildFollowButton(user),
        );
      },
    );
  }
}
