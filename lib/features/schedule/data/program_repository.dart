import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../bootstrap/providers.dart';
import '../../../core/database/tone_database.dart';
import '../../exercises/domain/prescription.dart';
import '../domain/calendar_date.dart';

typedef ExercisePlan = ({
  PlannedExercise plan,
  ExerciseDefinition exercise,
  ExerciseTranslation text,
});

typedef ScheduledActivity = ({
  ScheduledDay day,
  ProgramWeek week,
  WorkoutSession? session,
});

typedef ProgramCalendar = ({
  CalendarDate start,
  CalendarDate end,
  int offset,
  bool imported,
});

final programRepositoryProvider = Provider(
  (ref) => ProgramRepository(ref.watch(databaseProvider)),
);

final programProvider = StreamProvider(
  (ref) => ref.watch(programRepositoryProvider).watchProgram(),
);

final calendarTagsProvider = StreamProvider(
  (ref) => ref.watch(programRepositoryProvider).tags(),
);

final selectedDateProvider = NotifierProvider<SelectedDate, CalendarDate>(
  SelectedDate.new,
);

class SelectedDate extends Notifier<CalendarDate> {
  @override
  CalendarDate build() => CalendarDate.fromLocal(DateTime.now());

  void select(CalendarDate date) => state = date;
}

final calendarProvider = Provider<AsyncValue<ProgramCalendar>>((ref) {
  final program = ref.watch(programProvider);
  final start = ref.watch(
    preferencesProvider.select((s) => s.value?.programStart),
  );
  return program.whenData((row) {
    if (row == null) {
      final today = CalendarDate.fromLocal(DateTime.now());
      return (start: today, end: today, offset: 0, imported: false);
    }
    final original = CalendarDate.parse(row.sourceStart);
    final offset = start?.daysSince(original) ?? 0;
    return (
      start: original.add(offset),
      end: CalendarDate.parse(row.sourceEnd).add(offset),
      offset: offset,
      imported: true,
    );
  });
});

final scheduleRangeProvider = StreamProvider.autoDispose
    .family<
      Map<String, List<ScheduledActivity>>,
      ({CalendarDate first, CalendarDate last, int offset})
    >(
      (ref, range) => ref
          .watch(programRepositoryProvider)
          .activities(range.first, range.last, range.offset),
    );

final exercisePlansProvider = StreamProvider.autoDispose
    .family<List<ExercisePlan>, ({String day, String locale})>(
      (ref, key) =>
          ref.watch(programRepositoryProvider).exercises(key.day, key.locale),
    );

final scheduledDayProvider = StreamProvider.autoDispose
    .family<ScheduledActivity?, String>(
      (ref, key) => ref.watch(programRepositoryProvider).day(key),
    );

class ProgramRepository {
  const ProgramRepository(this.db);
  final ToneDatabase db;
  // The original storage ID keeps installed programs and backups compatible.
  static const id = 'xerces';
  static const customProgramId = 'custom';

  Stream<Program?> watchProgram() => (db.select(
    db.programs,
  )..where((p) => p.id.equals(id))).watchSingleOrNull();

  Future<Program> program() =>
      (db.select(db.programs)..where((p) => p.id.equals(id))).getSingle();

  Stream<Map<String, String>> tags() => db
      .select(db.calendarTags)
      .watch()
      .map(
        (rows) => {
          for (final row in rows)
            if (row.label != null) row.date: row.label!,
        },
      );

  Future<void> setTag(CalendarDate date, String text) async {
    final label = text.trim();
    if (label.length > 40) throw const FormatException('Invalid tag');
    await db
        .into(db.calendarTags)
        .insertOnConflictUpdate(
          CalendarTag(
            date: date.iso,
            label: label.isEmpty ? null : label,
            updatedAt: DateTime.now().toUtc(),
          ),
        );
  }

  /// An authored entry has no inherited load targets from the bundled plan.
  Future<String> addCustomExercise({
    required CalendarDate date,
    required String exerciseId,
    required String source,
    required String english,
    required String spanish,
    required int sets,
    required int reps,
    required bool perSide,
  }) => db.transaction(() async {
    final dayId = '$customProgramId:${date.iso}';
    final session = await (db.select(
      db.workoutSessions,
    )..where((s) => s.dayId.equals(dayId))).getSingleOrNull();
    if (session != null) {
      throw const FormatException('The routine has already started');
    }
    if (sets < 1 || sets > 30 || reps < 1 || reps > 200) {
      throw const FormatException('Invalid prescription');
    }
    final prescription = jsonEncode({
      'targets': [
        {
          'min': reps,
          'max': reps,
          'unit': 'reps',
          'scope': perSide ? 'side' : 'whole',
          'source': '$reps',
        },
      ],
      'rest': {
        'min': 60,
        'max': 60,
        'unit': 'seconds',
        'scope': 'whole',
        'source': '60 s',
      },
      'load': {
        'source': '',
        'options': [
          {'kind': 'unloaded'},
        ],
      },
    });
    await db.batch((batch) {
      batch.insert(
        db.programs,
        const Program(
          id: customProgramId,
          name: 'Custom',
          sourceStart: '1900-01-01',
          sourceEnd: '2200-12-31',
          seedVersion: 1,
          metadata: '{}',
        ),
        mode: InsertMode.insertOrIgnore,
      );
      batch.insert(
        db.programWeeks,
        const ProgramWeek(
          programId: customProgramId,
          number: 1,
          phase: '',
          deload: false,
        ),
        mode: InsertMode.insertOrIgnore,
      );
      batch.insert(
        db.scheduledDays,
        ScheduledDay(
          id: dayId,
          programId: customProgramId,
          sourceDate: date.iso,
          week: 1,
          activity: 'Custom',
        ),
        mode: InsertMode.insertOrIgnore,
      );
      batch.insert(
        db.exerciseDefinitions,
        ExerciseDefinition(
          id: exerciseId,
          reference: source,
          prescription: prescription,
        ),
        mode: InsertMode.insertOrIgnore,
      );
      for (final (locale, name) in [('en', english), ('es', spanish)]) {
        batch.insert(
          db.exerciseTranslations,
          ExerciseTranslation(
            exerciseId: exerciseId,
            locale: locale,
            name: name,
            technique: '',
            alternative: '',
          ),
          mode: InsertMode.insertOrIgnore,
        );
      }
    });
    final last =
        await (db.select(db.plannedExercises)
              ..where((p) => p.dayId.equals(dayId))
              ..orderBy([(p) => OrderingTerm.desc(p.position)])
              ..limit(1))
            .getSingleOrNull();
    final position = (last?.position ?? 0) + 1;
    if (position > 99) throw const FormatException('Routine is full');
    await db
        .into(db.plannedExercises)
        .insert(
          PlannedExercise(
            id: '$dayId:$position',
            dayId: dayId,
            exerciseId: exerciseId,
            position: position,
            sets: sets,
            prescription: prescription,
          ),
        );
    return dayId;
  });

  JoinedSelectStatement<HasResultSet, dynamic> _activities() {
    final d = db.scheduledDays;
    final w = db.programWeeks;
    final s = db.workoutSessions;
    return db.select(d).join([
      innerJoin(
        w,
        w.programId.equalsExp(d.programId) & w.number.equalsExp(d.week),
      ),
      leftOuterJoin(s, s.dayId.equalsExp(d.id)),
    ]);
  }

  ScheduledActivity _readActivity(TypedResult row) => (
    day: row.readTable(db.scheduledDays),
    week: row.readTable(db.programWeeks),
    session: row.readTableOrNull(db.workoutSessions),
  );

  Stream<ScheduledActivity?> day(String id) =>
      (_activities()..where(db.scheduledDays.id.equals(id)))
          .watchSingleOrNull()
          .map((row) => row == null ? null : _readActivity(row));

  Stream<Map<String, List<ScheduledActivity>>> activities(
    CalendarDate first,
    CalendarDate last,
    int offset,
  ) {
    final d = db.scheduledDays;
    final s = db.workoutSessions;
    return (_activities()
          ..where(
            s.date.isBetweenValues(first.iso, last.iso) |
                (s.dayId.isNull() &
                    ((d.programId.equals(id) &
                            d.sourceDate.isBetweenValues(
                              first.add(-offset).iso,
                              last.add(-offset).iso,
                            )) |
                        (d.programId.equals(customProgramId) &
                            d.sourceDate.isBetweenValues(
                              first.iso,
                              last.iso,
                            )))),
          )
          ..orderBy([OrderingTerm.asc(d.sourceDate)]))
        .watch()
        .map((rows) {
          final result = <String, List<ScheduledActivity>>{};
          for (final row in rows) {
            final entry = _readActivity(row);
            final date =
                entry.session?.date ??
                CalendarDate.parse(entry.day.sourceDate)
                    .add(entry.day.programId == id ? offset : 0)
                    .iso;
            (result[date] ??= []).add(entry);
          }
          return result;
        });
  }

  Stream<List<ExercisePlan>> exercises(String day, String locale) {
    final p = db.plannedExercises;
    final e = db.exerciseDefinitions;
    final t = db.exerciseTranslations;
    return (db.select(p).join([
            innerJoin(e, e.id.equalsExp(p.exerciseId)),
            innerJoin(
              t,
              t.exerciseId.equalsExp(e.id) & t.locale.equals(locale),
            ),
          ])
          ..where(p.dayId.equals(day))
          ..orderBy([OrderingTerm.asc(p.position)]))
        .watch()
        .map(
          (rows) => [
            for (final row in rows)
              (
                plan: row.readTable(p),
                exercise: row.readTable(e),
                text: row.readTable(t),
              ),
          ],
        );
  }

  Stream<List<ExerciseTranslation>> catalog(String locale) =>
      (db.select(db.exerciseTranslations)
            ..where((t) => t.locale.equals(locale))
            ..orderBy([(t) => OrderingTerm.asc(t.name)]))
          .watch();
}

extension ScheduledDetails on ScheduledActivity {
  QuantityRange? get duration {
    final encoded = day.duration;
    return encoded == null
        ? null
        : QuantityRange.fromJson(jsonDecode(encoded) as Map<String, Object?>);
  }
}
