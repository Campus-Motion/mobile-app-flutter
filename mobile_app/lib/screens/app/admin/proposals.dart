import 'package:flutter/material.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/models/organization_proposal.dart';
import 'package:mobile_app/screens/app/admin/proposal_detail_sheet.dart';
import 'package:mobile_app/services/admin_service.dart';
import 'package:mobile_app/services/error_messages.dart';
import 'package:mobile_app/widgets/empty_state.dart';
import 'package:mobile_app/widgets/error_state.dart';
import 'package:mobile_app/widgets/loading_state.dart';
import 'package:mobile_app/widgets/master_container.dart';
import 'package:mobile_app/widgets/proposal_card.dart';
import 'package:mobile_app/widgets/screen_header.dart';

/// Admin screen to review submitted club proposals across Pending, Approved
/// and Rejected tabs.
class AdminProposalsScreen extends StatefulWidget {
  const AdminProposalsScreen({super.key});

  @override
  State<AdminProposalsScreen> createState() => _AdminProposalsScreenState();
}

class _AdminProposalsScreenState extends State<AdminProposalsScreen> {
  final AdminService _service = AdminService();

  List<OrganizationProposal> _proposals = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool showLoading = true}) async {
    if (showLoading) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }
    try {
      final proposals = await _service.getProposals();
      if (!mounted) return;
      setState(() {
        _proposals = proposals;
        _isLoading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      final message = friendlyErrorMessage(
        e,
        action: 'Could not load club proposals',
      );
      if (showLoading || _proposals.isEmpty) {
        setState(() {
          _isLoading = false;
          _error = message;
        });
      } else {
        _showSnackBar(message);
      }
    }
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _replaceProposal(OrganizationProposal updated) {
    final index = _proposals.indexWhere((p) => p.id == updated.id);
    if (index >= 0) {
      _proposals[index] = updated;
    } else {
      _proposals.insert(0, updated);
    }
  }

  Future<bool> _approveProposal(
    OrganizationProposal proposal,
    String stravaClubId,
    List<String> sportTypes,
  ) async {
    try {
      await _service.approveProposal(
        proposal.id,
        stravaClubId: stravaClubId,
        sportTypes: sportTypes,
      );
      if (!mounted) return true;
      setState(() {
        _replaceProposal(proposal.copyWith(status: ProposalStatus.approved));
      });
      _showSnackBar('Approved ${proposal.clubName}.');
      return true;
    } catch (e) {
      if (!mounted) return false;
      _showSnackBar(
        friendlyErrorMessage(e, action: 'Could not approve proposal'),
      );
      return false;
    }
  }

  Future<bool> _rejectProposal(
    OrganizationProposal proposal,
    String reason,
  ) async {
    try {
      final updated = await _service.rejectProposal(proposal.id, reason);
      if (!mounted) return true;
      setState(() => _replaceProposal(updated));
      _showSnackBar('Rejected ${proposal.clubName}.');
      return true;
    } catch (e) {
      if (!mounted) return false;
      _showSnackBar(
        friendlyErrorMessage(e, action: 'Could not reject proposal'),
      );
      return false;
    }
  }

  void _openProposal(OrganizationProposal proposal) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.background,
      constraints: const BoxConstraints(maxWidth: MasterContainer.maxWidth),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => ProposalDetailSheet(
        proposal: proposal,
        onApprove: (clubId, sportTypes) =>
            _approveProposal(proposal, clubId, sportTypes),
        onReject: (reason) => _rejectProposal(proposal, reason),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: MasterContainer(
        scrollable: false,
        padding: EdgeInsets.zero,
        children: [
          const ScreenHeader(title: 'Club proposals'),
          const TabBar(
            indicatorColor: AppColors.primary,
            labelColor: AppColors.primaryDark,
            unselectedLabelColor: AppColors.textSecondary,
            labelStyle: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            tabs: [
              Tab(text: 'Pending'),
              Tab(text: 'Approved'),
              Tab(text: 'Rejected'),
            ],
          ),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) return const LoadingState();
    if (_error != null) {
      return ErrorState(
        message: _error!,
        retryLabel: 'Try again',
        onRetry: _load,
      );
    }
    return TabBarView(
      children: [
        _buildTab(ProposalStatus.pending),
        _buildTab(ProposalStatus.approved),
        _buildTab(ProposalStatus.rejected),
      ],
    );
  }

  Widget _buildTab(ProposalStatus status) {
    final items = _proposals.where((p) => p.status == status).toList();
    if (items.isEmpty) {
      final (IconData icon, String title, String subtitle) = switch (status) {
        ProposalStatus.pending => (
          Icons.inbox_outlined,
          'No pending proposals',
          'New club submissions will appear here.',
        ),
        ProposalStatus.approved => (
          Icons.check_circle_outline,
          'No approved proposals',
          'Approved clubs will appear here.',
        ),
        ProposalStatus.rejected => (
          Icons.cancel_outlined,
          'No rejected proposals',
          'Rejected proposals will appear here.',
        ),
      };
      return RefreshIndicator(
        onRefresh: () => _load(showLoading: false),
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: constraints.maxWidth,
                minHeight: constraints.maxHeight,
              ),
              child: Center(
                child: EmptyState(icon: icon, title: title, subtitle: subtitle),
              ),
            ),
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _load(showLoading: false),
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        itemCount: items.length,
        itemBuilder: (context, index) {
          final proposal = items[index];
          return ProposalCard(
            proposal: proposal,
            onTap: () => _openProposal(proposal),
          );
        },
      ),
    );
  }
}
