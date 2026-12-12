import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tone/app/app.dart';
import 'package:tone/bootstrap/providers.dart';
import 'package:tone/core/database/tone_database.dart';
import 'package:tone/features/exercises/data/wger_catalog.dart';
import 'package:tone/features/schedule/data/program_repository.dart';
import 'package:tone/features/schedule/domain/calendar_date.dart';

void main() {
  testWidgets('opens dark and switches among exactly three destinations', (
    tester,
  ) async {
    final db = ToneDatabase(NativeDatabase.memory());
    final container = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db)],
    );
    addTearDown(() async {
      container.dispose();
      await db.close();
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const ToneApp()),
    );
    await tester.pump();
    expect(
      Theme.of(tester.element(find.byType(AppBar))).brightness,
      Brightness.dark,
    );
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.properties.selected == true &&
            widget.properties.label == 'Calendar',
      ),
      findsOneWidget,
    );
    expect(find.byTooltip('Add exercise'), findsOneWidget);
    await tester.tap(find.text('Routine').last);
    await tester.pump();
    expect(find.text('Routine'), findsNWidgets(2));
    expect(find.byTooltip('Add exercise'), findsNothing);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.properties.selected == true &&
            widget.properties.label == 'Routine',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Exercises').last);
    await tester.pump();
    expect(find.text('Exercises'), findsNWidgets(2));
    await tester.tap(find.byTooltip('More options'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Progress'), findsOneWidget);
    await tester.tap(find.text('Settings'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Settings'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'long-press opens the tag editor and search opens exercise details',
    (tester) async {
      final db = ToneDatabase(NativeDatabase.memory());
      final today = CalendarDate.fromLocal(DateTime.now());
      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          calendarProvider.overrideWithValue(
            AsyncData((start: today, end: today, offset: 0, imported: false)),
          ),
          wgerCatalogProvider.overrideWith(
            (ref) async => const {
              'wger-272': WgerExercise(
                272,
                8,
                {
                  'en': (
                    name: 'Hammer Curls',
                    description: null,
                    author: null,
                    license: null,
                  ),
                },
                null,
                null,
              ),
            },
          ),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await db.close();
      });
      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const ToneApp()),
      );
      final label = '${today.format(DateFormat.yMMMMEEEEd('en'))}, Today';
      await tester.longPress(
        find.byWidgetPredicate(
          (widget) => widget is Semantics && widget.properties.label == label,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Edit date tag'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      await tester.tap(find.text('Exercises').last);
      await tester.pump();
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'hammer curls');
      await tester.pump();
      expect(find.text('Hammer Curls'), findsOneWidget);
      await tester.tap(find.text('Hammer Curls'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Add to routine'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
