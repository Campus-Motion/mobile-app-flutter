import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/models/organization_proposal.dart';
import 'package:mobile_app/widgets/app_card.dart';

/// One club proposal in the admin review list: club name, status badge,
/// contact name, submission date and a short preview.
class ProposalCard extends StatelessWidget {
  const ProposalCard({super.key, required this.proposal, this.onTap});

  final OrganizationProposal proposal;
  final VoidCallback? onTap;

  static String formatSubmittedDate(DateTime date) =>
      DateFormat('MMM d, yyyy').format(date);

  static Widget buildStatusBadge(ProposalStatus status) {
    final (
      IconData icon,
      String label,
      Color iconColor,
      Color textColor,
      Color bg,
      Color border,
    ) = switch (status) {
      ProposalStatus.pending => (
        Icons.schedule,
        'Pending',
        AppColors.primaryDark,
        AppColors.primaryDark,
        AppColors.primaryLight,
        AppColors.primary,
      ),
      ProposalStatus.approved => (
        Icons.check_circle_outline,
        'Approved',
        AppColors.success,
        AppColors.textPrimary,
        AppColors.surfaceLight,
        AppColors.success,
      ),
      ProposalStatus.rejected => (
        Icons.cancel_outlined,
        'Rejected',
        AppColors.error,
        AppColors.error,
        AppColors.surfaceLight,
        AppColors.error,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: border.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: iconColor),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: textColor,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rejectionReason = proposal.rejectionReason?.trim() ?? '';
    final description = proposal.description.trim();

    return AppCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      borderRadius: 16,
      border: Border.all(color: AppColors.divider),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  proposal.clubName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              buildStatusBadge(proposal.status),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${proposal.contactName} · ${formatSubmittedDate(proposal.submittedAt)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
          if (proposal.status == ProposalStatus.rejected &&
              rejectionReason.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              rejectionReason,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, color: AppColors.error),
            ),
          ] else if (description.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
