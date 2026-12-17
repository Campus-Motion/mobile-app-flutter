import 'package:flutter/material.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/models/organization.dart';
import 'package:mobile_app/services/admin_service.dart';
import 'package:mobile_app/services/error_messages.dart';
import 'package:mobile_app/widgets/app_button.dart';
import 'package:mobile_app/widgets/empty_state.dart';
import 'package:mobile_app/widgets/error_state.dart';
import 'package:mobile_app/widgets/loading_state.dart';
import 'package:mobile_app/widgets/master_container.dart';
import 'package:mobile_app/widgets/organization_card.dart';
import 'package:mobile_app/widgets/screen_header.dart';

/// Asks the admin to confirm pausing [organization]'s Strava relay and explains
/// the effect on the feed and club directory.
Future<bool> confirmPauseOrganization(
  BuildContext context,
  Organization organization,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text('Pause relay for ${organization.name}?'),
      content: const Text(
        'Its events will disappear from the feed and the club will be hidden '
        'from the directory until you resume it.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          style: TextButton.styleFrom(foregroundColor: AppColors.textSecondary),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          style: TextButton.styleFrom(foregroundColor: AppColors.error),
          child: const Text(
            'Pause relay',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

/// Calls [AdminService.updateOrganization] to pause or resume [organization]'s
/// relay, showing a success or friendly error [SnackBar], and returns the
/// updated organization (or `null` on failure).
Future<Organization?> setOrganizationRelayStatus(
  BuildContext context,
  Organization organization, {
  required bool pause,
}) async {
  try {
    final updated = await AdminService().updateOrganization(
      organization.id,
      status: pause ? OrganizationStatus.paused : OrganizationStatus.active,
    );
    if (!context.mounted) return null;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          pause
              ? 'Relay paused for ${updated.name}'
              : 'Relay resumed for ${updated.name}',
        ),
      ),
    );
    return updated;
  } catch (e) {
    if (!context.mounted) return null;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          friendlyErrorMessage(
            e,
            action: pause ? 'Could not pause relay' : 'Could not resume relay',
          ),
        ),
      ),
    );
    return null;
  }
}

/// Admin screen listing partner clubs with a status filter, edit navigation
/// and pause / resume controls for the Strava email relay.
class AdminOrganizationsScreen extends StatefulWidget {
  const AdminOrganizationsScreen({super.key});

  @override
  State<AdminOrganizationsScreen> createState() =>
      _AdminOrganizationsScreenState();
}

class _AdminOrganizationsScreenState extends State<AdminOrganizationsScreen> {
  final AdminService _service = AdminService();

  OrganizationStatus? _statusFilter;
  List<Organization> _organizations = [];
  bool _isLoading = true;
  String? _error;
  final Set<int> _pendingIds = {};
  int _loadId = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final loadId = ++_loadId;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final items = await _service.getOrganizations(status: _statusFilter);
      if (!mounted || loadId != _loadId) return;
      setState(() {
        _organizations = items;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted || loadId != _loadId) return;
      setState(() {
        _error = friendlyErrorMessage(e, action: 'Could not load clubs');
        _isLoading = false;
      });
    }
  }

  void _selectFilter(OrganizationStatus? status) {
    if (_statusFilter == status) return;
    setState(() => _statusFilter = status);
    _load();
  }

  void _applyUpdated(Organization updated) {
    setState(() {
      if (_statusFilter != null && updated.status != _statusFilter) {
        _organizations = _organizations
            .where((o) => o.id != updated.id)
            .toList();
      } else {
        _organizations = [
          for (final o in _organizations) o.id == updated.id ? updated : o,
        ];
      }
    });
  }

  Future<void> _openEdit(Organization organization) async {
    final result = await Navigator.pushNamed(
      context,
      AppRoutes.adminOrganizationEdit,
      arguments: organization,
    );
    if (!mounted) return;
    if (result is Organization) {
      _applyUpdated(result);
    } else {
      await _load();
    }
  }

  Future<void> _toggleStatus(Organization organization) async {
    if (_pendingIds.contains(organization.id)) return;
    final pausing = organization.status == OrganizationStatus.active;
    if (pausing) {
      final confirmed = await confirmPauseOrganization(context, organization);
      if (!confirmed || !mounted) return;
    }

    setState(() => _pendingIds.add(organization.id));
    final updated = await setOrganizationRelayStatus(
      context,
      organization,
      pause: pausing,
    );
    if (!mounted) return;
    if (updated != null) _applyUpdated(updated);
    setState(() => _pendingIds.remove(organization.id));
  }

  @override
  Widget build(BuildContext context) {
    return MasterContainer(
      padding: EdgeInsets.zero,
      onRefresh: _load,
      children: [
        const ScreenHeader(title: 'Partner clubs'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _filterChip('All', null),
                  _filterChip('Active', OrganizationStatus.active),
                  _filterChip('Paused', OrganizationStatus.paused),
                ],
              ),
              const SizedBox(height: 12),
              const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.schedule_outlined,
                    size: 16,
                    color: AppColors.textSecondary,
                  ),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'The Strava email relay checks announcements every 10 minutes.',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
        if (_isLoading)
          const LoadingState(height: 240)
        else if (_error != null)
          ErrorState(message: _error!, retryLabel: 'Try again', onRetry: _load)
        else if (_organizations.isEmpty)
          _buildEmpty()
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _organizations.length,
              itemBuilder: (context, index) =>
                  _buildCard(_organizations[index]),
            ),
          ),
      ],
    );
  }

  Widget _filterChip(String label, OrganizationStatus? status) {
    final selected = _statusFilter == status;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 13,
          fontWeight: selected ? FontWeight.bold : FontWeight.w500,
          color: selected ? AppColors.background : AppColors.textPrimary,
        ),
      ),
      selected: selected,
      showCheckmark: false,
      backgroundColor: AppColors.surfaceLight,
      selectedColor: AppColors.primaryDark,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(
          color: selected ? AppColors.primaryDark : AppColors.divider,
        ),
      ),
      onSelected: (_) => _selectFilter(status),
    );
  }

  Widget _buildEmpty() {
    final title = switch (_statusFilter) {
      OrganizationStatus.active => 'No active clubs',
      OrganizationStatus.paused => 'No paused clubs',
      _ => 'No partner clubs yet',
    };
    return EmptyState(
      icon: Icons.groups_outlined,
      title: title,
      subtitle: 'Approved partner clubs appear here.',
    );
  }

  Widget _buildCard(Organization organization) {
    final isActive = organization.status == OrganizationStatus.active;
    final isPending = _pendingIds.contains(organization.id);

    return OrganizationCard(
      organization: organization,
      onTap: isPending ? null : () => _openEdit(organization),
      badge: _statusBadge(organization.status),
      footer: Row(
        children: [
          Expanded(
            child: AppButton(
              text: 'Edit',
              icon: Icons.edit_outlined,
              variant: AppButtonVariant.outline,
              height: 48,
              onPressed: isPending ? null : () => _openEdit(organization),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: AppButton(
              text: isActive ? 'Pause' : 'Resume',
              icon: isActive
                  ? Icons.pause_circle_outline
                  : Icons.play_arrow_rounded,
              variant: isActive
                  ? AppButtonVariant.secondary
                  : AppButtonVariant.primary,
              height: 48,
              isLoading: isPending,
              onPressed: () => _toggleStatus(organization),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusBadge(OrganizationStatus status) {
    final isActive = status == OrganizationStatus.active;
    final label = switch (status) {
      OrganizationStatus.active => 'Active',
      OrganizationStatus.paused => 'Paused',
      OrganizationStatus.pending => 'Pending',
    };
    final icon = isActive
        ? Icons.check_circle_outline
        : Icons.pause_circle_outline;
    final foreground = isActive ? AppColors.primaryDark : AppColors.textPrimary;
    final background = isActive
        ? AppColors.primaryLight
        : AppColors.surfaceLight;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isActive ? AppColors.primaryLight : AppColors.divider,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: foreground),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: foreground,
            ),
          ),
        ],
      ),
    );
  }
}
