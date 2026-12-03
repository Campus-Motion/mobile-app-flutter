import 'package:flutter/material.dart';
import 'package:mobile_app/widgets/empty_state.dart';
import 'package:mobile_app/widgets/master_container.dart';
import 'package:mobile_app/widgets/screen_header.dart';

/// Entry point of the admin tools. Only admins reach it: [AppRoutes] shows
/// "Not authorized" to everyone else, and the backend answers 403.
class AdminIndexScreen extends StatelessWidget {
  const AdminIndexScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return MasterContainer(
      padding: EdgeInsets.zero,
      children: [
        const ScreenHeader(title: 'Admin'),
        const EmptyState(
          icon: Icons.admin_panel_settings_outlined,
          title: 'No admin tools yet',
          subtitle:
              'Club proposals, partner clubs and event moderation '
              'will appear here.',
        ),
      ],
    );
  }
}
