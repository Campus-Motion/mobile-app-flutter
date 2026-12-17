import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/widgets/log_activity_sheet.dart';

void main() {
  Widget buildSheetHost({
    Future<ImportedFitActivity?> Function()? onImportFitFile,
    Future<bool> Function(String fallbackType, bool isPublic)?
    onImportFitFolder,
    Future<bool> Function(LogActivitySubmission submission)? onSubmit,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () {
                showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => LogActivitySheet(
                    onImportFitFile: onImportFitFile ?? () async => null,
                    onImportFitFolder:
                        onImportFitFolder ?? (_, _) async => false,
                    onSubmit: onSubmit ?? (_) async => true,
                  ),
                );
              },
              child: const Text('Open sheet'),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> openSheet(WidgetTester tester) async {
    await tester.tap(find.text('Open sheet'));
    await tester.pumpAndSettle();
  }

  group('LogActivitySheet', () {
    testWidgets('defaults isPublic to false and submits validated payload', (
      tester,
    ) async {
      LogActivitySubmission? captured;

      await tester.pumpWidget(
        buildSheetHost(
          onSubmit: (submission) async {
            captured = submission;
            return true;
          },
        ),
      );
      await openSheet(tester);

      final switchTile = tester.widget<SwitchListTile>(
        find.byType(SwitchListTile),
      );
      expect(switchTile.value, isFalse);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Duration (minutes)'),
        '45',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Distance (km)'),
        '7,5',
      );

      await tester.tap(find.text('Save Activity'));
      await tester.pumpAndSettle();

      expect(captured, isNotNull);
      expect(captured!.type, 'run');
      expect(captured!.durationMinutes, 45.0);
      expect(captured!.distanceKm, 7.5);
      expect(captured!.isPublic, isFalse);
      expect(captured!.importedActivityId, isNull);
      expect(find.text('Log Activity'), findsNothing);
    });

    testWidgets('validates required name, numeric duration, and distance', (
      tester,
    ) async {
      var submitCount = 0;

      await tester.pumpWidget(
        buildSheetHost(
          onSubmit: (_) async {
            submitCount++;
            return true;
          },
        ),
      );
      await openSheet(tester);

      // Clear title and submit with empty duration.
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Activity Name'),
        '   ',
      );
      await tester.tap(find.text('Save Activity'));
      await tester.pump();

      expect(find.text('Please enter a name'), findsOneWidget);
      expect(find.text('Please enter duration'), findsOneWidget);
      expect(submitCount, 0);

      // Enter invalid duration and negative distance.
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Activity Name'),
        'Evening Swim',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Duration (minutes)'),
        'abc',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Distance (km)'),
        '-2',
      );
      await tester.ensureVisible(find.text('Save Activity'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save Activity'));
      await tester.pump();

      expect(find.text('Please enter a valid number'), findsOneWidget);
      expect(find.text('Please enter a valid distance'), findsOneWidget);
      expect(submitCount, 0);
    });

    testWidgets('updates default title on sport change and toggles public', (
      tester,
    ) async {
      LogActivitySubmission? captured;

      await tester.pumpWidget(
        buildSheetHost(
          onSubmit: (submission) async {
            captured = submission;
            return true;
          },
        ),
      );
      await openSheet(tester);

      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cycle').last);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Duration (minutes)'),
        '60',
      );
      await tester.tap(find.byType(SwitchListTile));
      await tester.pump();

      await tester.tap(find.text('Save Activity'));
      await tester.pumpAndSettle();

      expect(captured, isNotNull);
      expect(captured!.type, 'cycle');
      expect(captured!.title.toLowerCase(), contains('cycle'));
      expect(captured!.isPublic, isTrue);
      expect(captured!.distanceKm, isNull);
    });

    testWidgets(
      'imports FIT file with "other" sport, shows warning, and preserves exact metadata',
      (tester) async {
        LogActivitySubmission? captured;

        await tester.pumpWidget(
          buildSheetHost(
            onImportFitFile: () async => const ImportedFitActivity(
              activityId: 99,
              type: 'other',
              title: 'Imported FIT activity',
              durationMinutes: 42.7,
              distanceKm: 8.34,
            ),
            onSubmit: (submission) async {
              captured = submission;
              return true;
            },
          ),
        );
        await openSheet(tester);

        await tester.tap(find.text('Import a .FIT file'));
        await tester.pumpAndSettle();

        expect(find.text('FIT file imported'), findsOneWidget);
        expect(
          find.textContaining('please specify your sport'),
          findsOneWidget,
        );
        expect(find.text('43'), findsOneWidget);
        expect(find.text('8.3'), findsOneWidget);

        // Selecting a concrete sport clears the warning and keeps exact FIT numbers.
        await tester.tap(find.byType(DropdownButtonFormField<String>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Hike').last);
        await tester.pumpAndSettle();

        expect(find.textContaining('please specify your sport'), findsNothing);

        await tester.tap(find.text('Save Activity'));
        await tester.pumpAndSettle();

        expect(captured, isNotNull);
        expect(captured!.importedActivityId, 99);
        expect(captured!.type, 'hike');
        expect(captured!.durationMinutes, 42.7);
        expect(captured!.distanceKm, 8.34);
      },
    );

    testWidgets(
      'imports FIT file with custom title and integer distance, allows manual override',
      (tester) async {
        LogActivitySubmission? captured;

        await tester.pumpWidget(
          buildSheetHost(
            onImportFitFile: () async => const ImportedFitActivity(
              activityId: 55,
              type: 'run',
              title: 'Lakeside Tempo',
              durationMinutes: 30.2,
              distanceKm: 10.0,
            ),
            onSubmit: (submission) async {
              captured = submission;
              return true;
            },
          ),
        );
        await openSheet(tester);

        await tester.tap(find.text('Import a .FIT file'));
        await tester.pumpAndSettle();

        expect(find.text('Lakeside Tempo'), findsOneWidget);
        expect(find.text('10'), findsOneWidget);

        // User edits pre-filled duration and distance; edited values win.
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Duration (minutes)'),
          '35',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Distance (km)'),
          '11.2',
        );

        await tester.tap(find.text('Save Activity'));
        await tester.pumpAndSettle();

        expect(captured, isNotNull);
        expect(captured!.title, 'Lakeside Tempo');
        expect(captured!.durationMinutes, 35.0);
        expect(captured!.distanceKm, 11.2);
      },
    );

    testWidgets(
      'handles FIT folder import forwarding sport and visibility and closing on success',
      (tester) async {
        String? capturedType;
        bool? capturedPublic;

        await tester.pumpWidget(
          buildSheetHost(
            onImportFitFolder: (fallbackType, isPublic) async {
              capturedType = fallbackType;
              capturedPublic = isPublic;
              return true;
            },
          ),
        );
        await openSheet(tester);

        await tester.tap(find.byType(SwitchListTile));
        await tester.pump();

        await tester.tap(find.text('Import a .FIT folder'));
        await tester.pumpAndSettle();

        expect(capturedType, 'run');
        expect(capturedPublic, isTrue);
        expect(find.text('Log Activity'), findsNothing);
      },
    );

    testWidgets(
      'keeps sheet open and resets loading state when callbacks fail or return false',
      (tester) async {
        final fitCompleter = Completer<ImportedFitActivity?>();
        var shouldThrowFit = false;
        var shouldThrowFolder = false;
        var shouldThrowSubmit = false;

        await tester.pumpWidget(
          buildSheetHost(
            onImportFitFile: () {
              if (shouldThrowFit) return Future.error(Exception('boom'));
              return fitCompleter.future;
            },
            onImportFitFolder: (_, _) async {
              if (shouldThrowFolder) throw Exception('folder error');
              return false;
            },
            onSubmit: (_) async {
              if (shouldThrowSubmit) throw Exception('save error');
              return false;
            },
          ),
        );
        await openSheet(tester);

        // In-flight single FIT import shows spinner then resets on null.
        await tester.tap(find.text('Import a .FIT file'));
        await tester.pump();
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        fitCompleter.complete(null);
        await tester.pumpAndSettle();
        expect(find.byType(CircularProgressIndicator), findsNothing);

        // Throwing FIT file import resets cleanly.
        shouldThrowFit = true;
        await tester.tap(find.text('Import a .FIT file'));
        await tester.pumpAndSettle();
        expect(find.text('Log Activity'), findsOneWidget);

        // Folder returning false and throwing keep sheet open.
        await tester.tap(find.text('Import a .FIT folder'));
        await tester.pumpAndSettle();
        expect(find.text('Log Activity'), findsOneWidget);

        shouldThrowFolder = true;
        await tester.tap(find.text('Import a .FIT folder'));
        await tester.pumpAndSettle();
        expect(find.text('Log Activity'), findsOneWidget);

        // Submit returning false and throwing keep sheet open.
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Duration (minutes)'),
          '25',
        );
        await tester.tap(find.text('Save Activity'));
        await tester.pumpAndSettle();
        expect(find.text('Log Activity'), findsOneWidget);

        shouldThrowSubmit = true;
        await tester.tap(find.text('Save Activity'));
        await tester.pumpAndSettle();
        expect(find.text('Log Activity'), findsOneWidget);
      },
    );

    testWidgets('renders without overflow on a 320 px narrow screen', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildSheetHost());
      await openSheet(tester);

      expect(find.text('Log Activity'), findsOneWidget);
      expect(find.text('Import a .FIT file'), findsOneWidget);
      expect(find.text('Import a .FIT folder'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
