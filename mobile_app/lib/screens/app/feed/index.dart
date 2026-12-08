import 'package:flutter/material.dart';
import 'package:mobile_app/screens/app/feed/events_feed_view.dart';
import 'package:mobile_app/widgets/master_container.dart';
import 'package:mobile_app/widgets/screen_header.dart';

/// Standalone screen showing upcoming Campus Motion and partner club events.
class FeedIndexScreen extends StatelessWidget {
  const FeedIndexScreen({
    super.key,
    this.pageSize = EventsFeedView.defaultPageSize,
    this.nowProvider,
  });

  final int pageSize;
  final DateTime Function()? nowProvider;

  @override
  Widget build(BuildContext context) {
    return MasterContainer(
      scrollable: false,
      padding: EdgeInsets.zero,
      children: [
        const ScreenHeader(title: 'Events Feed'),
        Expanded(
          child: EventsFeedView(pageSize: pageSize, nowProvider: nowProvider),
        ),
      ],
    );
  }
}
