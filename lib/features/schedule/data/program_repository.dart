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

typedef ProgramCalendar = ({CalendarDate start, CalendarDate end, int offset});

final programRepositoryProvider = Provider(
  (ref) => ProgramRepository(ref.watch(databaseProvider)),
);

final programProvider = FutureProvider((ref) async {
  await ref.watch(programReadyProvider.future);
  return ref.watch(programRepositoryProvider).program();
});

final calendarProvider = Provider<AsyncValue<ProgramCalendar>>((ref) {
  final program = ref.watch(programProvider);
  final start = ref.watch(
    preferencesProvider.select((s) => s.value?.programStart),
  );
  return program.whenData((row) {
    final original = CalendarDate.parse(row.sourceStart);
    final offset = start?.daysSince(original) ?? 0;
    return (
      start: original.add(offset),
      end: CalendarDate.parse(row.sourceEnd).add(offset),
      offset: offset,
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
  static const id = 'xerces';

  Future<Program> program() =>
      (db.select(db.programs)..where((p) => p.id.equals(id))).getSingle();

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
            d.programId.equals(id) &
                (s.date.isBetweenValues(first.iso, last.iso) |
                    (s.dayId.isNull() &
                        d.sourceDate.isBetweenValues(
                          first.add(-offset).iso,
                          last.add(-offset).iso,
                        ))),
          )
          ..orderBy([OrderingTerm.asc(d.sourceDate)]))
        .watch()
        .map((rows) {
          final result = <String, List<ScheduledActivity>>{};
          for (final row in rows) {
            final entry = _readActivity(row);
            final date =
                entry.session?.date ??
                CalendarDate.parse(entry.day.sourceDate).add(offset).iso;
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
