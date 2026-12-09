import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/constants/activity_types.dart';
import 'package:mobile_app/widgets/activity_sort_dropdown.dart';
import 'package:mobile_app/widgets/activity_type_filter_dropdown.dart';

void main() {
  group('ActivitySortDropdown widget tests', () {
    testWidgets(
      'meets 48x48 minimum tap target, shows all options with active checkmark, and updates on selection',
      (tester) async {
        var selected = ActivitySortOption.newest;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) {
                  return Align(
                    alignment: Alignment.topRight,
                    child: ActivitySortDropdown(
                      selectedOption: selected,
                      onSelected: (option) {
                        setState(() {
                          selected = option;
                        });
                      },
                    ),
                  );
                },
              ),
            ),
          ),
        );

        final buttonFinder = find.byKey(
          const ValueKey<String>('activity_sort_button'),
        );
        expect(buttonFinder, findsOneWidget);
        expect(find.text('Newest'), findsOneWidget);

        final buttonSize = tester.getSize(buttonFinder);
        expect(buttonSize.width, greaterThanOrEqualTo(48));
        expect(buttonSize.height, greaterThanOrEqualTo(48));

        await tester.tap(buttonFinder);
        await tester.pumpAndSettle();

        expect(find.text('Newest'), findsNWidgets(2));
        expect(find.text('Longest distance'), findsOneWidget);
        expect(find.text('Longest duration'), findsOneWidget);
        expect(find.byIcon(Icons.check), findsOneWidget);

        await tester.tap(
          find.byKey(
            const ValueKey<String>('activity_sort_option_longestDistance'),
          ),
        );
        await tester.pumpAndSettle();

        expect(selected, ActivitySortOption.longestDistance);
        expect(find.text('Longest distance'), findsOneWidget);
      },
    );

    testWidgets(
      'wraps without overflow alongside ActivityTypeFilterDropdown at 320px width with 1.5x text scale',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
              child: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: 272,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Wrap(
                        alignment: WrapAlignment.end,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          ActivitySortDropdown(
                            selectedOption: ActivitySortOption.longestDistance,
                            onSelected: (_) {},
                          ),
                          ActivityTypeFilterDropdown(
                            selectedTypes: Set<String>.from(
                              ActivityType.allKeySet,
                            ),
                            onToggle: (_) {},
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        final buttonSize = tester.getSize(
          find.byKey(const ValueKey<String>('activity_sort_button')),
        );
        expect(buttonSize.width, greaterThanOrEqualTo(48));
        expect(buttonSize.height, greaterThanOrEqualTo(48));
      },
    );
  });
}
