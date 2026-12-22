import 'package:flutter/material.dart';
import 'package:mobile_app/models/event.dart';
import 'package:mobile_app/models/organization.dart';
import 'package:mobile_app/screens/app/organizations/strava_link.dart';
import 'package:mobile_app/services/admin_service.dart';
import 'package:mobile_app/services/error_messages.dart';
import 'package:mobile_app/widgets/app_button.dart';
import 'package:mobile_app/widgets/empty_state.dart';
import 'package:mobile_app/widgets/error_state.dart';
import 'package:mobile_app/widgets/event_preview_card.dart';
import 'package:mobile_app/widgets/filter_choice_chip.dart';
import 'package:mobile_app/widgets/loading_state.dart';
import 'package:mobile_app/widgets/master_container.dart';
import 'package:mobile_app/widgets/screen_header.dart';
import 'package:mobile_app/widgets/status_badge.dart';

/// Admin moderation of upcoming events, filterable by club and source: hide
/// an event from the feed and club pages, or pin it to the top of the feed.
class AdminEventsScreen extends StatefulWidget {
  const AdminEventsScreen({super.key});

  @override
  State<AdminEventsScreen> createState() => _AdminEventsScreenState();
}

class _AdminEventsScreenState extends State<AdminEventsScreen> {
  final AdminService _service = AdminService();

  List<Organization> _organizations = [];
  int? _organizationFilter;
  EventSource? _sourceFilter;
  List<Event> _events = [];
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
      // The club filter options are loaded once, with the first events.
      final results = await Future.wait<List<Object>>([
        _service.getEvents(
          after: DateTime.now(),
          organizationId: _organizationFilter,
          source: _sourceFilter,
        ),
        if (_organizations.isEmpty) _service.getOrganizations(),
      ]);
      if (!mounted || loadId != _loadId) return;
      setState(() {
        _events = results[0] as List<Event>;
        if (results.length > 1) {
          _organizations = results[1] as List<Organization>;
        }
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted || loadId != _loadId) return;
      setState(() {
        _error = friendlyErrorMessage(e, action: 'Could not load events');
        _isLoading = false;
      });
    }
  }

  void _filterBy({int? organizationId, EventSource? source}) {
    setState(() {
      _organizationFilter = organizationId;
      _sourceFilter = source;
    });
    _load();
  }

  Future<void> _update(
    Event event, {
    bool? isHidden,
    bool? isPinned,
    required String success,
  }) async {
    if (_pendingIds.contains(event.id)) return;
    setState(() => _pendingIds.add(event.id));
    try {
      final updated = await _service.updateEvent(
        event.id,
        isHidden: isHidden,
        isPinned: isPinned,
      );
      if (!mounted) return;
      setState(() {
        _events = [for (final e in _events) e.id == updated.id ? updated : e];
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(success)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(e, action: 'Could not update the event'),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _pendingIds.remove(event.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return MasterContainer(
      padding: EdgeInsets.zero,
      onRefresh: _load,
      children: [
        const ScreenHeader(title: 'Relayed events'),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilterChoiceChip(
                    label: 'All sources',
                    selected: _sourceFilter == null,
                    onSelected: () =>
                        _filterBy(organizationId: _organizationFilter),
                  ),
                  for (final (source, label) in const [
                    (EventSource.strava, 'Strava'),
                    (EventSource.campusMotion, 'Campus Motion'),
                  ])
                    FilterChoiceChip(
                      label: label,
                      selected: _sourceFilter == source,
                      onSelected: () => _filterBy(
                        organizationId: _organizationFilter,
                        source: source,
                      ),
                    ),
                ],
              ),
              if (_organizations.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilterChoiceChip(
                      label: 'All clubs',
                      selected: _organizationFilter == null,
                      onSelected: () => _filterBy(source: _sourceFilter),
                    ),
                    for (final organization in _organizations)
                      FilterChoiceChip(
                        label: organization.name,
                        selected: _organizationFilter == organization.id,
                        onSelected: () => _filterBy(
                          organizationId: organization.id,
                          source: _sourceFilter,
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        if (_isLoading)
          const LoadingState(height: 240)
        else if (_error != null)
          ErrorState(message: _error!, retryLabel: 'Try again', onRetry: _load)
        else if (_events.isEmpty)
          const EmptyState(
            icon: Icons.event_busy_outlined,
            title: 'No upcoming events',
            subtitle: 'Events matching these filters appear here.',
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _events.length,
              itemBuilder: (context, index) => _buildCard(_events[index]),
            ),
          ),
      ],
    );
  }

  Widget _buildCard(Event event) {
    final isPending = _pendingIds.contains(event.id);
    final stravaUrl = event.externalUrl;

    return EventPreviewCard(
      event: event,
      fullWidth: true,
      // Admins check the source announcement before moderating it.
      onTap: isStravaEventUrl(stravaUrl)
          ? () => openStravaLink(context, stravaUrl!)
          : null,
      footer: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (event.isHidden || event.isPinned) ...[
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                if (event.isHidden)
                  const StatusBadge(
                    icon: Icons.visibility_off_outlined,
                    label: 'Hidden',
                  ),
                if (event.isPinned)
                  const StatusBadge(
                    icon: Icons.push_pin_outlined,
                    label: 'Pinned',
                    highlighted: true,
                  ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              Expanded(
                child: AppButton(
                  text: event.isHidden ? 'Unhide' : 'Hide',
                  icon: event.isHidden
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  variant: AppButtonVariant.outline,
                  height: 48,
                  onPressed: isPending
                      ? null
                      : () => _update(
                          event,
                          isHidden: !event.isHidden,
                          success: event.isHidden
                              ? '${event.title} is visible again'
                              : '${event.title} is hidden from the feed',
                        ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppButton(
                  text: event.isPinned ? 'Unpin' : 'Pin',
                  icon: Icons.push_pin_outlined,
                  variant: event.isPinned
                      ? AppButtonVariant.secondary
                      : AppButtonVariant.primary,
                  height: 48,
                  onPressed: isPending
                      ? null
                      : () => _update(
                          event,
                          isPinned: !event.isPinned,
                          success: event.isPinned
                              ? '${event.title} is no longer pinned'
                              : '${event.title} is pinned to the feed',
                        ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
