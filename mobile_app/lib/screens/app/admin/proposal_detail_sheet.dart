import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/models/organization.dart';
import 'package:mobile_app/models/organization_proposal.dart';
import 'package:mobile_app/screens/app/organizations/strava_link.dart';
import 'package:mobile_app/services/admin_service.dart';
import 'package:mobile_app/widgets/activity_type_filter_bar.dart';
import 'package:mobile_app/widgets/app_button.dart';
import 'package:mobile_app/widgets/labeled_text_field.dart';
import 'package:mobile_app/widgets/proposal_card.dart';

typedef ApproveProposalCallback =
    Future<bool> Function(String stravaClubId, List<String> sportTypes);
typedef RejectProposalCallback = Future<bool> Function(String reason);

/// Bottom sheet displaying all fields of an [OrganizationProposal] with
/// approve and reject actions when the proposal is still pending.
class ProposalDetailSheet extends StatefulWidget {
  const ProposalDetailSheet({
    super.key,
    required this.proposal,
    required this.onApprove,
    required this.onReject,
  });

  final OrganizationProposal proposal;
  final ApproveProposalCallback onApprove;
  final RejectProposalCallback onReject;

  /// Extracts a numeric Strava club ID from a club URL when present.
  static String? extractStravaClubId(String url) {
    final match = RegExp(
      r'^https://(?:www\.)?strava\.com/clubs/(\d+)/?$',
    ).firstMatch(url.trim());
    return match?.group(1);
  }

  static bool isValidStravaClubId(String value) =>
      RegExp(r'^\d+$').hasMatch(value.trim());

  @override
  State<ProposalDetailSheet> createState() => _ProposalDetailSheetState();
}

class _ProposalDetailSheetState extends State<ProposalDetailSheet> {
  bool _isApproving = false;
  bool _isRejecting = false;
  String? _lastClubId;
  List<String> _lastSports = const [];
  String _lastRejectionReason = '';

  bool get _isSubmitting => _isApproving || _isRejecting;

  Future<void> _handleApprove() async {
    if (_isSubmitting) return;
    final approval = await _showApproveDialog();
    if (!mounted || approval == null) return;

    _lastClubId = approval.$1;
    _lastSports = approval.$2;

    setState(() => _isApproving = true);
    var succeeded = false;
    try {
      succeeded = await widget.onApprove(approval.$1, approval.$2);
    } finally {
      if (mounted) {
        if (succeeded) {
          Navigator.pop(context);
        } else {
          setState(() => _isApproving = false);
        }
      }
    }
  }

  Future<void> _handleReject() async {
    if (_isSubmitting) return;
    final reason = await _showRejectDialog();
    if (!mounted || reason == null) return;

    _lastRejectionReason = reason;

    setState(() => _isRejecting = true);
    var succeeded = false;
    try {
      succeeded = await widget.onReject(reason);
    } finally {
      if (mounted) {
        if (succeeded) {
          Navigator.pop(context);
        } else {
          setState(() => _isRejecting = false);
        }
      }
    }
  }

  Future<(String, List<String>)?> _showApproveDialog() =>
      showDialog<(String, List<String>)>(
        context: context,
        builder: (_) => _ApproveProposalDialog(
          clubName: widget.proposal.clubName,
          initialClubId:
              _lastClubId ??
              ProposalDetailSheet.extractStravaClubId(
                widget.proposal.stravaUrl,
              ) ??
              '',
          initialSports: _lastSports,
        ),
      );

  Future<String?> _showRejectDialog() => showDialog<String>(
    context: context,
    builder: (_) => _RejectProposalDialog(
      clubName: widget.proposal.clubName,
      initialReason: _lastRejectionReason,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final proposal = widget.proposal;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.85;
    final submittedLabel = DateFormat(
      'MMM d, yyyy · HH:mm',
    ).format(proposal.submittedAt);
    final description = proposal.description.trim();
    final rejectionReason = proposal.rejectionReason?.trim() ?? '';

    return PopScope(
      canPop: !_isSubmitting,
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 12),
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.divider,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            proposal.clubName,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          ProposalCard.buildStatusBadge(proposal.status),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: _isSubmitting
                          ? null
                          : () => Navigator.pop(context),
                      tooltip: 'Close',
                      icon: const Icon(
                        Icons.close,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: AppColors.divider),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _DetailField(label: 'Submitted', value: submittedLabel),
                      _DetailField(
                        label: 'Description',
                        value: description.isNotEmpty
                            ? description
                            : 'No description provided.',
                      ),
                      _DetailField(
                        label: 'Strava club',
                        value: proposal.stravaUrl,
                        trailing: isStravaClubUrl(proposal.stravaUrl)
                            ? TextButton.icon(
                                onPressed: () =>
                                    openStravaLink(context, proposal.stravaUrl),
                                icon: const Icon(Icons.open_in_new, size: 18),
                                label: const Text('View on Strava'),
                                style: TextButton.styleFrom(
                                  foregroundColor: AppColors.primaryDark,
                                  padding: EdgeInsets.zero,
                                ),
                              )
                            : null,
                      ),
                      _DetailField(
                        label: 'Contact name',
                        value: proposal.contactName,
                      ),
                      _DetailField(
                        label: 'Contact email',
                        value: proposal.contactEmail,
                      ),
                      CheckboxListTile(
                        value: proposal.isOrganizer,
                        onChanged: null,
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: const Text(
                          'Confirmed organizer of this club and agreed to list '
                          'its public events.',
                          style: TextStyle(
                            fontSize: 14,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      if (rejectionReason.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceLight,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: AppColors.error.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Row(
                                children: [
                                  Icon(
                                    Icons.cancel_outlined,
                                    size: 16,
                                    color: AppColors.error,
                                  ),
                                  SizedBox(width: 6),
                                  Text(
                                    'Rejection reason',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.error,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                rejectionReason,
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (proposal.status == ProposalStatus.pending) ...[
                        const SizedBox(height: 20),
                        AppButton(
                          text: 'Approve',
                          variant: AppButtonVariant.primary,
                          isLoading: _isApproving,
                          onPressed: _isSubmitting ? null : _handleApprove,
                        ),
                        const SizedBox(height: 12),
                        AppButton(
                          text: 'Reject',
                          variant: AppButtonVariant.danger,
                          isLoading: _isRejecting,
                          onPressed: _isSubmitting ? null : _handleReject,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DetailField extends StatelessWidget {
  const _DetailField({required this.label, required this.value, this.trailing});

  final String label;
  final String value;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(fontSize: 15, color: AppColors.textPrimary),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class _ApproveProposalDialog extends StatefulWidget {
  const _ApproveProposalDialog({
    required this.clubName,
    required this.initialClubId,
    required this.initialSports,
  });

  final String clubName;
  final String initialClubId;
  final List<String> initialSports;

  @override
  State<_ApproveProposalDialog> createState() => _ApproveProposalDialogState();
}

class _ApproveProposalDialogState extends State<_ApproveProposalDialog> {
  late final TextEditingController _clubIdController;
  late final Set<String> _selectedSports;

  @override
  void initState() {
    super.initState();
    _clubIdController = TextEditingController(text: widget.initialClubId);
    _selectedSports = Set<String>.from(widget.initialSports);
  }

  @override
  void dispose() {
    _clubIdController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final clubId = _clubIdController.text.trim();
    final clubIdValid = ProposalDetailSheet.isValidStravaClubId(clubId);
    final canConfirm = clubIdValid && _selectedSports.isNotEmpty;

    return AlertDialog(
      title: const Text('Approve club'),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Confirm approval of ${widget.clubName}. '
                'This publishes the club as active. '
                'Remember to have the service account join the club on Strava, '
                'otherwise its events will not be relayed.',
                style: const TextStyle(
                  fontSize: 14,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              LabeledTextField(
                label: 'Strava club ID',
                controller: _clubIdController,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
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
                selectedTypes: _selectedSports,
                onToggle: (type) {
                  setState(() {
                    if (!_selectedSports.remove(type)) {
                      _selectedSports.add(type);
                    }
                  });
                },
              ),
              if (!clubIdValid || _selectedSports.isEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  !clubIdValid
                      ? 'Enter the numeric club ID from Strava.'
                      : 'Select at least one sport.',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: canConfirm
              ? () => Navigator.pop(context, (clubId, _selectedSports.toList()))
              : null,
          style: TextButton.styleFrom(foregroundColor: AppColors.primaryDark),
          child: const Text('Confirm approval'),
        ),
      ],
    );
  }
}

class _RejectProposalDialog extends StatefulWidget {
  const _RejectProposalDialog({
    required this.clubName,
    required this.initialReason,
  });

  final String clubName;
  final String initialReason;

  @override
  State<_RejectProposalDialog> createState() => _RejectProposalDialogState();
}

class _RejectProposalDialogState extends State<_RejectProposalDialog> {
  late final TextEditingController _reasonController;

  @override
  void initState() {
    super.initState();
    _reasonController = TextEditingController(text: widget.initialReason);
  }

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const minLength = AdminService.minRejectionReasonLength;
    final trimmed = _reasonController.text.trim();
    final remaining = minLength - trimmed.length;
    final canConfirm = remaining <= 0;

    return AlertDialog(
      title: const Text('Reject proposal'),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Explain why ${widget.clubName} was rejected.',
                style: const TextStyle(
                  fontSize: 14,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              LabeledTextField(
                label: 'Rejection reason',
                controller: _reasonController,
                maxLines: 3,
                onChanged: (_) => setState(() {}),
              ),
              Text(
                canConfirm
                    ? 'Reason looks good.'
                    : 'Enter at least $minLength characters '
                          '($remaining more needed).',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: canConfirm ? () => Navigator.pop(context, trimmed) : null,
          style: TextButton.styleFrom(foregroundColor: AppColors.error),
          child: const Text('Confirm rejection'),
        ),
      ],
    );
  }
}
