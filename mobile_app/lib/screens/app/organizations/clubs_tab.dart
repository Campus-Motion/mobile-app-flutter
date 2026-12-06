import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/models/organization.dart';
import 'package:mobile_app/screens/app/organizations/follow_toggle.dart';
import 'package:mobile_app/services/organization_service.dart';
import 'package:mobile_app/widgets/app_button.dart';
import 'package:mobile_app/widgets/empty_state.dart';
import 'package:mobile_app/widgets/error_state.dart';
import 'package:mobile_app/widgets/loading_state.dart';
import 'package:mobile_app/widgets/organization_card.dart';
import 'package:mobile_app/widgets/search_field.dart';

/// The Clubs tab of the Social screen: the clubs the user follows, then
/// the directory of partner clubs with a search.
class ClubsTab extends StatefulWidget {
  const ClubsTab({super.key});

  @override
  State<ClubsTab> createState() => _ClubsTabState();
}

class _ClubsTabState extends State<ClubsTab> with OrganizationFollowToggle {
  final OrganizationService _service = OrganizationService();
  final TextEditingController _searchController = TextEditingController();
  Timer? _searchDebounce;

  List<Organization> _clubs = [];
  List<Organization> _followed = [];
  bool _isLoading = true;
  bool _failed = false;

  /// Only the latest load may update the screen.
  int _loadId = 0;

  String get _query => _searchController.text.trim();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final query = _query;
    final loadId = ++_loadId;
    setState(() {
      _isLoading = true;
      _failed = false;
    });
    try {
      await OrganizationFollowToggle.pendingFollows();
      final results = await Future.wait([
        _service.getOrganizations(query: query),
        _service.getFollowedOrganizations(),
      ]);
      // Ignore a response that a newer load or search has replaced.
      if (!mounted || loadId != _loadId) return;
      setState(() {
        _clubs = results[0];
        _followed = results[1]
            .where((o) => o.status == OrganizationStatus.active)
            .toList();
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted || loadId != _loadId) return;
      setState(() {
        _failed = true;
        _isLoading = false;
      });
    }
  }

  void _onSearchChanged(String _) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), _load);
  }

  /// Shows [organization] with its new follow state in both lists.
  void _apply(Organization organization) {
    setState(() {
      _clubs = [
        for (final o in _clubs) o.id == organization.id ? organization : o,
      ];
      _followed = organization.isFollowed
          ? [
              for (final o in _followed)
                if (o.id != organization.id) o,
              organization,
            ]
          : _followed.where((o) => o.id != organization.id).toList();
    });
  }

  Future<void> _open(Organization organization) async {
    await Navigator.pushNamed(
      context,
      AppRoutes.organizationDetails,
      arguments: organization.id,
    );
    if (!mounted) return;
    _load(); // The follow state may have changed on the club page.
  }

  Widget _card(Organization organization) => OrganizationCard(
    organization: organization,
    onTap: () => _open(organization),
    onFollowToggle: () => toggleFollow(organization, _apply),
  );

  @override
  Widget build(BuildContext context) {
    final showFollowed = _query.isEmpty && _followed.isNotEmpty;
    final header = <Widget>[
      SearchField(
        controller: _searchController,
        onChanged: _onSearchChanged,
        hintText: 'Search clubs',
      ),
      const SizedBox(height: 12),
      AppButton(
        text: 'Add your club',
        icon: Icons.add,
        variant: AppButtonVariant.outline,
        height: 44,
        onPressed: () =>
            Navigator.pushNamed(context, AppRoutes.proposeOrganization),
      ),
      if (!_isLoading && !_failed && showFollowed) ...[
        _sectionTitle('Clubs you follow'),
        ..._followed.map(_card),
      ],
      if (!_isLoading && !_failed && _clubs.isNotEmpty)
        _sectionTitle(showFollowed ? 'All clubs' : 'Clubs'),
      if (_isLoading) const LoadingState(height: 200),
      if (_failed)
        ErrorState(message: 'Clubs are unavailable right now.', onRetry: _load),
      if (!_isLoading && !_failed && _clubs.isEmpty)
        EmptyState(
          icon: Icons.groups_outlined,
          title: _query.isEmpty
              ? 'No partner clubs yet'
              : 'No clubs match "$_query"',
        ),
    ];
    final clubs = _isLoading || _failed ? const <Organization>[] : _clubs;

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _load,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
        itemCount: header.length + clubs.length,
        itemBuilder: (context, index) => index < header.length
            ? header[index]
            : _card(clubs[index - header.length]),
      ),
    );
  }

  Widget _sectionTitle(String title) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 12),
    child: Text(
      title,
      style: const TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.bold,
        color: AppColors.textPrimary,
      ),
    ),
  );
}
