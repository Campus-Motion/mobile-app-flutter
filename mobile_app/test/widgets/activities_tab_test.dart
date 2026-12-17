import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/activity.dart';
import 'package:mobile_app/widgets/activities_tab.dart';
import 'package:mobile_app/widgets/activity_card.dart';
import 'package:mobile_app/widgets/empty_state.dart';
import 'package:mobile_app/widgets/error_state.dart';
import 'package:mobile_app/widgets/loading_state.dart';
import 'package:mobile_app/widgets/weekly_summary_card.dart';

void main() {
  final sampleActivities = [
    Activity(
      id: 1,
      title: 'Morning Campus Run',
      type: 'run',
      userId: 1,
      isPublic: false,
      duration: 30,
      distanceKm: 5.5,
      createdAt: DateTime(2026, 12, 15, 8, 0),
    ),
    Activity(
      id: 2,
      title: 'Dorigny Bike Loop',
      type: 'cycle',
      userId: 1,
      isPublic: true,
      duration: 60,
      distanceKm: 22.0,
      createdAt: DateTime(2026, 12, 14, 17, 0),
    ),
  ];

  // The weekly summary is tall enough to push the list below an 800x600
  // view, so the list tests use a taller one.
  void useTallView(WidgetTester tester) {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
  }

  Widget buildTab({
    List<Activity>? activities,
    List<Activity> pendingActivities = const [],
    bool isLoading = false,
    String? errorMessage,
    bool hasMore = false,
    bool isLoadingMore = false,
    String? loadMoreErrorMessage,
    bool isSyncingPending = false,
    Future<void> Function()? onRefresh,
    VoidCallback? onStartActivity,
    VoidCallback? onSyncPending,
    VoidCallback? onLoadMore,
    ValueChanged<Activity>? onActivityTap,
    ValueChanged<Activity>? onDeleteActivity,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: ActivitiesTab(
          activities: activities ?? sampleActivities,
          pendingActivities: pendingActivities,
          isLoading: isLoading,
          errorMessage: errorMessage,
          hasMore: hasMore,
          isLoadingMore: isLoadingMore,
          loadMoreErrorMessage: loadMoreErrorMessage,
          isSyncingPending: isSyncingPending,
          onRefresh: onRefresh ?? () async {},
          onStartActivity: onStartActivity ?? () {},
          onSyncPending: onSyncPending ?? () {},
          onLoadMore: onLoadMore ?? () {},
          onActivityTap: onActivityTap ?? (_) {},
          onDeleteActivity: onDeleteActivity ?? (_) {},
        ),
      ),
    );
  }

  group('ActivitiesTab', () {
    testWidgets('shows LoadingState while loading', (tester) async {
      await tester.pumpWidget(buildTab(isLoading: true));
      expect(find.byType(LoadingState), findsOneWidget);
      expect(find.byType(ActivityCard), findsNothing);
    });

    testWidgets('shows ErrorState and triggers retry when empty with error', (
      tester,
    ) async {
      var refreshed = 0;
      await tester.pumpWidget(
        buildTab(
          activities: const [],
          errorMessage: 'Failed to load',
          onRefresh: () async => refreshed++,
        ),
      );

      expect(find.byType(ErrorState), findsOneWidget);
      expect(find.byType(WeeklySummaryCard), findsNothing);
      await tester.tap(find.text('Retry'));
      await tester.pump();
      expect(refreshed, 1);
    });

    testWidgets('shows EmptyState when user has no activities', (tester) async {
      await tester.pumpWidget(buildTab(activities: const []));
      expect(find.byType(EmptyState), findsOneWidget);
      expect(find.text('No activities tracked yet.'), findsOneWidget);
    });

    testWidgets(
      'renders activities, pending sync banner, tap, and delete confirmation',
      (tester) async {
        useTallView(tester);
        var started = 0;
        var synced = 0;
        Activity? tapped;
        Activity? deleted;

        await tester.pumpWidget(
          buildTab(
            pendingActivities: [sampleActivities.first],
            onStartActivity: () => started++,
            onSyncPending: () => synced++,
            onActivityTap: (a) => tapped = a,
            onDeleteActivity: (a) => deleted = a,
          ),
        );

        expect(find.text('1 activity waiting to sync'), findsOneWidget);
        expect(find.byType(ActivityCard), findsNWidgets(2));

        await tester.tap(find.text('Start activity'));
        await tester.tap(find.text('Sync now'));
        expect(started, 1);
        expect(synced, 1);

        await tester.tap(find.text('Morning Campus Run'));
        expect(tapped?.id, 1);

        // Long press opens confirmation dialog; Cancel does not delete.
        await tester.longPress(find.text('Morning Campus Run'));
        await tester.pumpAndSettle();
        expect(find.text('Delete Activity'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(deleted, isNull);

        // Confirming Delete invokes callback.
        await tester.longPress(find.text('Morning Campus Run'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
        expect(deleted?.id, 1);
      },
    );

    testWidgets('handles search, clear button, and load-more footer states', (
      tester,
    ) async {
      useTallView(tester);
      var loadedMore = 0;
      await tester.pumpWidget(
        buildTab(hasMore: true, onLoadMore: () => loadedMore++),
      );

      await tester.enterText(
        find.byKey(const ValueKey<String>('activity_search_field')),
        'Unknown Query',
      );
      await tester.pumpAndSettle();

      expect(find.text('No matching activities'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('load_more_activities_button')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey<String>('load_more_activities_button')),
      );
      expect(loadedMore, 1);

      await tester.tap(
        find.byKey(const ValueKey<String>('activity_search_clear_button')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ActivityCard), findsNWidgets(2));

      final listScrollable = find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      );

      // Loading-more spinner state.
      await tester.pumpWidget(buildTab(hasMore: true, isLoadingMore: true));
      await tester.scrollUntilVisible(
        find.byType(LoadingState),
        200,
        scrollable: listScrollable,
      );
      expect(find.byType(LoadingState), findsOneWidget);

      // Load-more error retry state.
      await tester.pumpWidget(
        buildTab(
          hasMore: true,
          loadMoreErrorMessage: 'Network error',
          onLoadMore: () => loadedMore++,
        ),
      );
      await tester.scrollUntilVisible(
        find.text('Network error'),
        200,
        scrollable: listScrollable,
      );
      await tester.tap(find.text('Retry'));
      expect(loadedMore, 2);
    });
  });
}
