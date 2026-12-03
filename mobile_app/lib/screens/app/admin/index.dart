import 'package:flutter/material.dart';
import 'package:mobile_app/widgets/empty_state.dart';
import 'package:mobile_app/widgets/master_container.dart';

/// Entry point of the admin tools. Only admins reach it: [AppRoutes] shows
/// "Not authorized" to everyone else, and the backend answers 403.
class AdminIndexScreen extends StatelessWidget {
  const AdminIndexScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return MasterContainer(
      padding: EdgeInsets.zero,
      children: [
        Padding(
          padding: const EdgeInsets.all(20.0),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back_ios),
                tooltip: 'Back',
                onPressed: () => Navigator.pop(context),
              ),
              const Expanded(
                child: Text(
                  'Admin',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(width: 48),
            ],
          ),
        ),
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
