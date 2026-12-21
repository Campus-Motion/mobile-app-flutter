import 'package:flutter/material.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/models/activity_type.dart';
import 'package:mobile_app/models/organization.dart';
import 'package:mobile_app/screens/app/admin/organization_managers.dart';
import 'package:mobile_app/screens/app/admin/organizations.dart';
import 'package:mobile_app/screens/app/organizations/propose.dart';
import 'package:mobile_app/services/admin_service.dart';
import 'package:mobile_app/services/error_messages.dart';
import 'package:mobile_app/widgets/activity_type_filter_bar.dart';
import 'package:mobile_app/widgets/app_button.dart';
import 'package:mobile_app/widgets/app_card.dart';
import 'package:mobile_app/widgets/error_state.dart';
import 'package:mobile_app/widgets/labeled_text_field.dart';
import 'package:mobile_app/widgets/loading_state.dart';
import 'package:mobile_app/widgets/master_container.dart';
import 'package:mobile_app/widgets/screen_header.dart';

/// Admin form for editing a partner organization's metadata, sport types,
/// Strava club ID, relay status and community managers.
class AdminOrganizationEditScreen extends StatefulWidget {
  const AdminOrganizationEditScreen({
    super.key,
    required this.organizationId,
    this.initialOrganization,
  });

  /// Null when the route was opened without a valid id.
  final int? organizationId;

  /// Optional preloaded organization to avoid refetching when opened from the
  /// admin list.
  final Organization? initialOrganization;

  /// Validates an optional HTTPS logo URL. Empty clears `logo_url`.
  static String? validateLogoUrl(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.contains(RegExp(r'\s'))) {
      return 'Enter a valid https:// image URL';
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      return 'Enter a valid https:// image URL';
    }
    return null;
  }

  /// Validates an optional numeric Strava club ID. Empty unlinks the club.
  static String? validateStravaClubId(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) return null;
    if (!RegExp(r'^\d+$').hasMatch(trimmed)) {
      return 'Use digits only (from the Strava club link)';
    }
    return null;
  }

  @override
  State<AdminOrganizationEditScreen> createState() =>
      _AdminOrganizationEditScreenState();
}

class _AdminOrganizationEditScreenState
    extends State<AdminOrganizationEditScreen> {
  final AdminService _service = AdminService();
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _description = TextEditingController();
  final _logoUrl = TextEditingController();
  final _stravaClubId = TextEditingController();

  Organization? _organization;
  Set<String> _sportTypes = {};
  bool _isLoading = true;
  String? _error;
  bool _isSaving = false;
  bool _isTogglingStatus = false;

  bool get _isBusy => _isSaving || _isTogglingStatus;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialOrganization;
    if (initial != null) {
      _populate(initial);
      _isLoading = false;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _logoUrl.dispose();
    _stravaClubId.dispose();
    super.dispose();
  }

  void _populate(Organization organization) {
    _organization = organization;
    _name.text = organization.name;
    _description.text = organization.description;
    _logoUrl.text = organization.logoUrl ?? '';
    _stravaClubId.text = organization.stravaClubId ?? '';
    _sportTypes = organization.sportTypes
        .map(ActivityType.normalizeKey)
        .toSet();
  }

  Future<void> _load() async {
    final id = widget.organizationId;
    if (id == null) {
      setState(() {
        _isLoading = false;
        _error = 'This club could not be found.';
      });
      return;
    }
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final organization = await _service.getOrganization(id);
      if (!mounted) return;
      setState(() {
        _populate(organization);
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyErrorMessage(e, action: 'Could not load this club');
        _isLoading = false;
      });
    }
  }

  String? _nameError(String? v) =>
      ProposeOrganizationScreen.validateRequired(v, 'Club name');

  String? _descriptionError(String? v) =>
      ProposeOrganizationScreen.validateRequired(v, 'Description');

  bool get _isValid =>
      _nameError(_name.text) == null &&
      _descriptionError(_description.text) == null &&
      AdminOrganizationEditScreen.validateLogoUrl(_logoUrl.text) == null &&
      AdminOrganizationEditScreen.validateStravaClubId(_stravaClubId.text) ==
          null &&
      _sportTypes.isNotEmpty;

  void _toggleSport(String key) {
    setState(() {
      if (!_sportTypes.remove(key)) {
        _sportTypes.add(key);
      }
    });
  }

  Future<void> _save() async {
    final organization = _organization;
    if (organization == null || _isBusy) return;
    if (!_formKey.currentState!.validate() || !_isValid) return;

    setState(() => _isSaving = true);
    final logo = _logoUrl.text.trim();
    final stravaClubId = _stravaClubId.text.trim();
    final orderedSports = [
      for (final type in ActivityType.values)
        if (_sportTypes.contains(type.key)) type.key,
    ];
    try {
      final updated = await _service.updateOrganization(
        organization.id,
        name: _name.text,
        description: _description.text,
        logoUrl: logo.isEmpty ? null : logo,
        clearLogoUrl: logo.isEmpty,
        stravaClubId: stravaClubId.isEmpty ? null : stravaClubId,
        unlinkStrava: stravaClubId.isEmpty,
        sportTypes: orderedSports,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Club updated')));
      Navigator.pop(context, updated);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(e, action: 'Could not save club changes'),
          ),
        ),
      );
    }
  }

  Future<void> _toggleStatus() async {
    final organization = _organization;
    if (organization == null || _isBusy) return;
    final pausing = organization.status == OrganizationStatus.active;
    if (pausing) {
      final confirmed = await confirmPauseOrganization(context, organization);
      if (!confirmed || !mounted) return;
    }

    setState(() => _isTogglingStatus = true);
    final updated = await setOrganizationRelayStatus(
      context,
      organization,
      pause: pausing,
    );
    if (!mounted) return;
    setState(() {
      if (updated != null) _organization = updated;
      _isTogglingStatus = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MasterContainer(
      padding: EdgeInsets.zero,
      children: [
        const ScreenHeader(title: 'Edit club'),
        if (_isLoading)
          const LoadingState(height: 240)
        else if (_error != null)
          ErrorState(
            message: _error!,
            retryLabel: 'Try again',
            onRetry: widget.organizationId == null ? null : _load,
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: _buildForm(_organization!),
          ),
      ],
    );
  }

  Widget _buildForm(Organization organization) {
    final isActive = organization.status == OrganizationStatus.active;
    return Form(
      key: _formKey,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      onChanged: () => setState(() {}),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LabeledTextField(
            label: 'Club name',
            controller: _name,
            enabled: !_isBusy,
            validator: _nameError,
          ),
          LabeledTextField(
            label: 'Short description',
            controller: _description,
            enabled: !_isBusy,
            maxLines: 4,
            maxLength: ProposeOrganizationScreen.maxDescriptionLength,
            validator: _descriptionError,
          ),
          LabeledTextField(
            label: 'Logo URL (optional)',
            controller: _logoUrl,
            enabled: !_isBusy,
            keyboardType: TextInputType.url,
            validator: AdminOrganizationEditScreen.validateLogoUrl,
          ),
          LabeledTextField(
            label: 'Strava club ID (optional)',
            controller: _stravaClubId,
            enabled: !_isBusy,
            keyboardType: TextInputType.number,
            validator: AdminOrganizationEditScreen.validateStravaClubId,
          ),
          const Padding(
            padding: EdgeInsets.only(bottom: 16),
            child: Text(
              'Leave empty to unlink the club from the Strava email relay.',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
          ),
          const Text(
            'Sports',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          ActivityTypeFilterBar(
            selectedTypes: _sportTypes,
            onToggle: _toggleSport,
          ),
          if (_sportTypes.isEmpty) ...[
            const SizedBox(height: 8),
            const Row(
              children: [
                Icon(Icons.error_outline, size: 16, color: AppColors.error),
                SizedBox(width: 6),
                Text(
                  'Select at least one sport',
                  style: TextStyle(fontSize: 12, color: AppColors.error),
                ),
              ],
            ),
          ],
          const SizedBox(height: 24),
          AppButton(
            text: 'Save changes',
            isLoading: _isSaving,
            onPressed: _isValid && !_isBusy ? _save : null,
          ),
          const SizedBox(height: 24),
          AppCard(
            padding: const EdgeInsets.all(16),
            borderRadius: 16,
            border: Border.all(color: AppColors.divider),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isActive ? 'Relay is active' : 'Relay is paused',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  isActive
                      ? 'New Strava event announcements are checked every 10 '
                            'minutes. Pausing hides this club and its events '
                            'from members.'
                      : 'This club and its events are currently hidden from '
                            'the directory and feed.',
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 16),
                AppButton(
                  text: isActive ? 'Pause relay' : 'Resume relay',
                  icon: isActive
                      ? Icons.pause_circle_outline
                      : Icons.play_arrow_rounded,
                  variant: isActive
                      ? AppButtonVariant.danger
                      : AppButtonVariant.primary,
                  isLoading: _isTogglingStatus,
                  onPressed: _isBusy ? null : _toggleStatus,
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          OrganizationManagersSection(organizationId: organization.id),
          const SizedBox(height: 32),
        ],
      ),
    );
  }
}
