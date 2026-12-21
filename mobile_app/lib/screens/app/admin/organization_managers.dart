import 'package:flutter/material.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/models/user.dart';
import 'package:mobile_app/services/admin_service.dart';
import 'package:mobile_app/services/error_messages.dart';
import 'package:mobile_app/services/user_service.dart';
import 'package:mobile_app/widgets/error_state.dart';
import 'package:mobile_app/widgets/loading_state.dart';
import 'package:mobile_app/widgets/user_list_tile.dart';
import 'package:mobile_app/widgets/user_search_field.dart';

/// "Community managers" section of the admin club form: lists the managers of
/// organization [organizationId], adds one by username search and removes one
/// after confirmation. The backend gives them the community manager rights.
class OrganizationManagersSection extends StatefulWidget {
  const OrganizationManagersSection({super.key, required this.organizationId});

  final int organizationId;

  @override
  State<OrganizationManagersSection> createState() =>
      _OrganizationManagersSectionState();
}

class _OrganizationManagersSectionState
    extends State<OrganizationManagersSection> {
  final AdminService _service = AdminService();

  List<User> _managers = [];
  bool _isLoading = true;
  String? _error;
  final Set<int> _pendingIds = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final managers = await _service.getManagers(widget.organizationId);
      if (!mounted) return;
      setState(() {
        _managers = managers;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyErrorMessage(
          e,
          action: 'Could not load community managers',
        );
        _isLoading = false;
      });
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _add(User user) async {
    if (_pendingIds.contains(user.id)) return;
    if (_managers.any((m) => m.id == user.id)) {
      _showMessage('${user.username} is already a community manager');
      return;
    }
    await _update(
      user,
      () => _service.addManager(widget.organizationId, user.id),
      success: '${user.username} is now a community manager',
      failure: 'Could not add ${user.username}',
    );
  }

  Future<void> _remove(User user) async {
    if (_pendingIds.contains(user.id)) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Remove ${user.username}?'),
        content: const Text(
          'They will no longer manage this club in Campus Motion.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.textSecondary,
            ),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text(
              'Remove',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _update(
      user,
      () => _service.removeManager(widget.organizationId, user.id),
      success: '${user.username} is no longer a community manager',
      failure: 'Could not remove ${user.username}',
    );
  }

  /// Runs [request] for [user] and shows the managers it returns.
  Future<void> _update(
    User user,
    Future<List<User>> Function() request, {
    required String success,
    required String failure,
  }) async {
    setState(() => _pendingIds.add(user.id));
    try {
      final managers = await request();
      if (!mounted) return;
      setState(() => _managers = managers);
      _showMessage(success);
    } catch (e) {
      if (!mounted) return;
      _showMessage(friendlyErrorMessage(e, action: failure));
    } finally {
      if (mounted) setState(() => _pendingIds.remove(user.id));
    }
  }

  Widget _actionButton(User user, {required bool remove}) {
    if (_pendingIds.contains(user.id)) {
      return const SizedBox(
        width: 48,
        height: 48,
        child: Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppColors.primary,
            ),
          ),
        ),
      );
    }
    return IconButton(
      tooltip: remove
          ? 'Remove ${user.username}'
          : 'Add ${user.username} as manager',
      icon: Icon(
        remove ? Icons.person_remove_outlined : Icons.person_add_alt_outlined,
        color: remove ? AppColors.error : AppColors.primaryDark,
      ),
      onPressed: () => remove ? _remove(user) : _add(user),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Community managers',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 12),
        if (_isLoading)
          const LoadingState(height: 120)
        else if (_error != null)
          ErrorState(message: _error!, retryLabel: 'Try again', onRetry: _load)
        else ...[
          if (_managers.isEmpty)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text(
                'No community managers yet.',
                style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
              ),
            ),
          for (final manager in _managers)
            UserListTile(
              user: manager,
              subtitle: 'Community manager',
              trailing: _actionButton(manager, remove: true),
            ),
          const SizedBox(height: 4),
          // Searched only once the current managers are known, so a
          // duplicate is caught before the request.
          UserSearchField(
            shrinkWrap: true,
            onSearch: UserService().searchUsers,
            resultBuilder: (context, user) => UserListTile(
              user: user,
              trailing: _actionButton(user, remove: false),
            ),
          ),
        ],
      ],
    );
  }
}
