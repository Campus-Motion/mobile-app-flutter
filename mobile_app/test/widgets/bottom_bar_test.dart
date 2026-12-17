import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/widgets/bottom_bar.dart';
import 'package:mobile_app/widgets/campus_icon.dart';

class _RecordingNavigatorObserver extends NavigatorObserver {
  final List<String?> pushedRoutes = [];
  final List<String?> replacedRoutes = [];
  final List<Object?> replacedArguments = [];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushedRoutes.add(route.settings.name);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    replacedRoutes.add(newRoute?.settings.name);
    replacedArguments.add(newRoute?.settings.arguments);
  }
}

void main() {
  group('CampusMotionBottomBar Tests', () {
    test('AppRoutes.tabRoute maps indices to tab route names', () {
      expect(AppRoutes.tabRoute(0), AppRoutes.dashboard);
      expect(AppRoutes.tabRoute(1), AppRoutes.trail);
      expect(AppRoutes.tabRoute(2), AppRoutes.social);
      expect(AppRoutes.tabRoute(3), AppRoutes.profile);
      expect(AppRoutes.tabRoute(99), AppRoutes.dashboard);
    });

    testWidgets(
      'uses AppColors.primaryDark for active tab and textMuted for inactive',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              bottomNavigationBar: CampusMotionBottomBar(currentIndex: 1),
            ),
          ),
        );

        final sportText = tester.widget<Text>(find.text('Sport'));
        final homeText = tester.widget<Text>(find.text('Home'));
        final icons = tester
            .widgetList<CampusIcon>(find.byType(CampusIcon))
            .toList();
        final sportIcon = icons.firstWhere(
          (i) => i.type == CampusIconType.sport,
        );
        final homeIcon = icons.firstWhere((i) => i.type == CampusIconType.home);

        expect(sportText.style?.color, AppColors.primaryDark);
        expect(sportText.style?.fontWeight, FontWeight.bold);
        expect(sportIcon.color, AppColors.primaryDark);
        expect(sportIcon.active, isTrue);

        expect(homeText.style?.color, AppColors.textMuted);
        expect(homeText.style?.fontWeight, FontWeight.normal);
        expect(homeIcon.color, AppColors.textMuted);
        expect(homeIcon.active, isFalse);
      },
    );

    testWidgets('each tab is one selectable button with its name', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            bottomNavigationBar: CampusMotionBottomBar(currentIndex: 1),
          ),
        ),
      );

      for (final label in ['Home', 'Sport', 'Social', 'Profile']) {
        expect(find.bySemanticsLabel(label), findsOneWidget);
      }
      expect(
        tester.getSemantics(find.bySemanticsLabel('Sport')),
        isSemantics(
          label: 'Sport',
          isButton: true,
          hasSelectedState: true,
          isSelected: true,
          hasTapAction: true,
        ),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Home')),
        isSemantics(
          label: 'Home',
          isButton: true,
          hasSelectedState: true,
          hasTapAction: true,
        ),
      );
      semantics.dispose();
    });

    testWidgets('each tab is at least 48 by 48 logical pixels', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            bottomNavigationBar: CampusMotionBottomBar(currentIndex: 0),
          ),
        ),
      );

      final tabs = find.descendant(
        of: find.byType(CampusMotionBottomBar),
        matching: find.byType(GestureDetector),
      );
      expect(tabs, findsNWidgets(4));
      for (var i = 0; i < 4; i++) {
        final size = tester.getSize(tabs.at(i));
        expect(size.width, greaterThanOrEqualTo(48));
        expect(size.height, greaterThanOrEqualTo(48));
      }
    });

    testWidgets('tapping the active tab does not navigate', (tester) async {
      final observer = _RecordingNavigatorObserver();

      await tester.pumpWidget(
        MaterialApp(
          navigatorObservers: [observer],
          initialRoute: AppRoutes.dashboard,
          routes: {
            AppRoutes.dashboard: (_) => const Scaffold(
              body: Text('Dashboard Screen'),
              bottomNavigationBar: CampusMotionBottomBar(currentIndex: 0),
            ),
            AppRoutes.trail: (_) => const Scaffold(body: Text('Sport Screen')),
          },
        ),
      );

      observer.pushedRoutes.clear();
      observer.replacedRoutes.clear();

      await tester.tap(find.text('Home'));
      await tester.pumpAndSettle();

      expect(observer.pushedRoutes, isEmpty);
      expect(observer.replacedRoutes, isEmpty);
      expect(find.text('Dashboard Screen'), findsOneWidget);
    });

    testWidgets(
      'tapping another tab replaces the current route with the target tab route',
      (tester) async {
        final observer = _RecordingNavigatorObserver();

        await tester.pumpWidget(
          MaterialApp(
            navigatorObservers: [observer],
            initialRoute: AppRoutes.dashboard,
            routes: {
              AppRoutes.dashboard: (_) => const Scaffold(
                body: Text('Dashboard Screen'),
                bottomNavigationBar: CampusMotionBottomBar(currentIndex: 0),
              ),
              AppRoutes.trail: (_) => const Scaffold(
                body: Text('Sport Screen'),
                bottomNavigationBar: CampusMotionBottomBar(currentIndex: 1),
              ),
              AppRoutes.social: (_) => const Scaffold(
                body: Text('Social Screen'),
                bottomNavigationBar: CampusMotionBottomBar(currentIndex: 2),
              ),
              AppRoutes.profile: (_) => const Scaffold(
                body: Text('Profile Screen'),
                bottomNavigationBar: CampusMotionBottomBar(currentIndex: 3),
              ),
            },
          ),
        );

        observer.pushedRoutes.clear();
        observer.replacedRoutes.clear();
        observer.replacedArguments.clear();

        await tester.tap(find.text('Sport'));
        await tester.pumpAndSettle();

        expect(observer.pushedRoutes, isEmpty);
        expect(observer.replacedRoutes, [AppRoutes.trail]);
        expect(observer.replacedArguments, [0]);
        expect(find.text('Sport Screen'), findsOneWidget);

        await tester.tap(find.text('Profile'));
        await tester.pumpAndSettle();

        expect(observer.pushedRoutes, isEmpty);
        expect(observer.replacedRoutes, [AppRoutes.trail, AppRoutes.profile]);
        expect(observer.replacedArguments, [0, 1]);
        expect(find.text('Profile Screen'), findsOneWidget);

        await tester.tap(find.text('Home'));
        await tester.pumpAndSettle();

        expect(observer.pushedRoutes, isEmpty);
        expect(observer.replacedRoutes, [
          AppRoutes.trail,
          AppRoutes.profile,
          AppRoutes.dashboard,
        ]);
        expect(observer.replacedArguments, [0, 1, 3]);
        expect(find.text('Dashboard Screen'), findsOneWidget);
      },
    );
  });
}
