import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tone/core/database/tone_database.dart';
import 'package:tone/features/exercises/data/wger_catalog.dart';
import 'package:tone/features/schedule/data/program_repository.dart';
import 'package:tone/features/schedule/domain/calendar_date.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'loads the bundled catalog and adds a real exercise to a routine',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final catalog = await container.read(wgerCatalogProvider.future);
      expect(catalog.length, greaterThan(200));
      expect(catalog.length, lessThan(300));
      expect(
        catalog.values.every(
          (entry) => entry.image != null || entry.video != null,
        ),
        isTrue,
      );
      final exercise = catalog.values.singleWhere(
        (entry) => entry.text('en').name.toLowerCase() == 'hammer curls',
      );
      expect(exercise.category, 8);
      expect(exercise.video?.url, startsWith('https://wger.de/'));

      final database = ToneDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      final repo = ProgramRepository(database);
      final date = CalendarDate(2026, 12, 14);
      final id = await repo.addCustomExercise(
        date: date,
        exerciseId: exercise.key,
        source: exercise.source,
        english: exercise.text('en').name,
        spanish: exercise.text('es').name,
        sets: 2,
        reps: 10,
        perSide: false,
      );
      final rows = await repo.exercises(id, 'en').first;
      expect(rows.single.text.name, 'Hammer Curls');
      expect(rows.single.plan.sets, 2);
      expect(
        (await repo.activities(date, date, 0).first)[date.iso]?.single.day.id,
        id,
      );
    },
  );
}
