import 'package:flutter/material.dart';
import 'package:mobile_app/widgets/empty_state.dart';

/// Placeholder tab for the upcoming Connected Trail feature in the Activity Hub.
class ConnectedTrailTab extends StatelessWidget {
  const ConnectedTrailTab({super.key});

  @override
  Widget build(BuildContext context) {
    return const EmptyState(
      icon: Icons.map_outlined,
      title: 'Connected trail coming soon',
      subtitle: 'The connected campus trail is not available yet.',
    );
  }
}
