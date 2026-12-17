import 'package:flutter/material.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/models/event.dart';
import 'package:mobile_app/widgets/app_button.dart';
import 'package:mobile_app/widgets/empty_state.dart';
import 'package:mobile_app/widgets/error_state.dart';
import 'package:mobile_app/widgets/event_preview_card.dart';
import 'package:mobile_app/widgets/loading_state.dart';

/// Events tab of the Activity Hub showing the user's upcoming and past joined
/// events plus a button to browse the events feed.
class ActivityEventsTab extends StatelessWidget {
  final bool isLoading;
  final String? errorMessage;
  final List<Event> upcomingEvents;
  final List<Event> pastEvents;
  final VoidCallback onRetry;
  final ValueChanged<int> onEventTap;
  final VoidCallback onFindEvents;

  const ActivityEventsTab({
    super.key,
    required this.isLoading,
    this.errorMessage,
    required this.upcomingEvents,
    required this.pastEvents,
    required this.onRetry,
    required this.onEventTap,
    required this.onFindEvents,
  });

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24.0),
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

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const LoadingState();
    }
    // A failed load keeps its error and a retry, not an empty list.
    if (errorMessage != null) {
      return ErrorState(message: errorMessage!, onRetry: onRetry);
    }

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 20),
      children: [
        _buildSectionTitle('My upcoming events'),
        const SizedBox(height: 15),
        if (upcomingEvents.isEmpty)
          const EmptyState(
            icon: Icons.event_available_outlined,
            title: 'No upcoming events',
            subtitle: 'Events you join show up here.',
          )
        else
          SizedBox(
            height: EventPreviewCard.size,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              padding: const EdgeInsets.symmetric(horizontal: 24.0),
              itemCount: upcomingEvents.length,
              itemBuilder: (context, index) {
                final event = upcomingEvents[index];
                return EventPreviewCard(
                  event: event,
                  onTap: () => onEventTap(event.id),
                );
              },
            ),
          ),
        const SizedBox(height: 20),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0),
          child: AppButton(
            text: 'Find events',
            icon: Icons.search,
            variant: AppButtonVariant.outline,
            onPressed: onFindEvents,
          ),
        ),
        if (pastEvents.isNotEmpty) ...[
          const SizedBox(height: 35),
          _buildSectionTitle('Past events'),
          const SizedBox(height: 15),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24.0),
            child: Column(
              children: [
                for (final event in pastEvents)
                  EventPreviewCard(
                    event: event,
                    fullWidth: true,
                    onTap: () => onEventTap(event.id),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
