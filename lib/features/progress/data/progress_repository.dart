import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../bootstrap/providers.dart';
import '../../../core/database/tone_database.dart';
import '../../../core/localization/formatting.dart';
import '../../exercises/domain/prescription.dart';
import '../../schedule/domain/calendar_date.dart';

enum Metric {
  weight,
  waist,
  chest,
  armLeft,
  armRight,
  forearmLeft,
  forearmRight,
  thighLeft,
  thighRight,
  calfLeft,
  calfRight,
  height,
  bmi;

  MeasurementUnit? get unit => switch (this) {
    weight => MeasurementUnit.mass,
    bmi => null,
    _ => MeasurementUnit.length,
  };
}

typedef MeasurementEntry = ({
  MeasurementRecord record,
  Map<Metric, double> values,
});
typedef TrainingDay = ({
  WorkoutSession session,
  ScheduledDay day,
  int planned,
  int done,
});
typedef HistoricalSet = ({
  WorkoutSession session,
  SetLog log,
  PlannedExercise plan,
});

final progressRepositoryProvider = Provider(
  (ref) => ProgressRepository(ref.watch(databaseProvider)),
);
final measurementsProvider = StreamProvider.autoDispose(
  (ref) => ref.watch(progressRepositoryProvider).measurements(),
);
final trainingHistoryProvider = StreamProvider.autoDispose
    .family<List<TrainingDay>, String?>(
      (ref, exercise) =>
          ref.watch(progressRepositoryProvider).history(exercise),
    );
final exerciseHistoryProvider = StreamProvider.autoDispose
    .family<List<HistoricalSet>, String>(
      (ref, exercise) =>
          ref.watch(progressRepositoryProvider).exerciseHistory(exercise),
    );

final weeklyPlannedProvider = StreamProvider.autoDispose
    .family<Map<String, int>, ({String? exercise, int offset})>(
      (ref, query) => ref
          .watch(progressRepositoryProvider)
          .weeklyPlanned(query.exercise, query.offset),
    );

class ProgressRepository {
  const ProgressRepository(this.db);
  final ToneDatabase db;

  Stream<Map<String, int>> weeklyPlanned(String? exercise, int offset) => db
      .customSelect(
        '''
    SELECT date(COALESCE(s.date, CASE WHEN d.program_id = 'xerces'
             THEN date(d.source_date, ?1) ELSE d.source_date END), 'weekday 0', '-6 days') AS monday,
           SUM(p.sets) AS planned
      FROM planned_exercises p
      JOIN scheduled_days d ON d.id = p.day_id
      LEFT JOIN workout_sessions s ON s.day_id = d.id
     WHERE (?2 IS NULL OR p.exercise_id = ?2)
     GROUP BY monday
    ''',
        variables: [
          Variable(offset >= 0 ? '+$offset days' : '$offset days'),
          Variable<String>(exercise),
        ],
        readsFrom: {db.plannedExercises, db.scheduledDays, db.workoutSessions},
      )
      .watch()
      .map(
        (rows) => {
          for (final row in rows)
            row.read<String>('monday'): row.read<int>('planned'),
        },
      );

  Stream<List<MeasurementEntry>> measurements() {
    final record = db.measurementRecords;
    final values = db.measurementValues;
    return (db.select(record).join([
            innerJoin(values, values.recordId.equalsExp(record.id)),
          ])
          ..where(record.deleted.equals(false))
          ..orderBy([
            OrderingTerm.asc(record.date),
            OrderingTerm.asc(record.updatedAt),
          ]))
        .watch()
        .map((rows) {
          final result = <String, MeasurementEntry>{};
          for (final row in rows) {
            final entry = row.readTable(record);
            final value = row.readTable(values);
            (result[entry.id] ??= (
              record: entry,
              values: {},
            )).values[Metric.values.byName(value.metric)] = value.value;
          }
          return result.values.toList(growable: false);
        });
  }

  Future<void> save(
    CalendarDate date,
    Map<Metric, double> values, {
    String? id,
    String? notes,
  }) async {
    if (values.isEmpty ||
        values.entries.any(
          (v) => v.key == Metric.bmi || !v.value.isFinite || v.value <= 0,
        )) {
      throw const FormatException('Invalid measurements');
    }
    final key = id ?? const Uuid().v4();
    await db.transaction(() async {
      await db
          .into(db.measurementRecords)
          .insertOnConflictUpdate(
            MeasurementRecordsCompanion.insert(
              id: key,
              date: date.iso,
              updatedAt: DateTime.now().toUtc(),
              notes: Value(notes),
            ),
          );
      await (db.delete(
        db.measurementValues,
      )..where((v) => v.recordId.equals(key))).go();
      await db.batch(
        (batch) => batch.insertAll(db.measurementValues, [
          for (final entry in values.entries)
            MeasurementValuesCompanion.insert(
              recordId: key,
              metric: entry.key.name,
              value: entry.value,
            ),
        ]),
      );
    });
  }

  Future<void> delete(String id) => db.transaction(() async {
    await (db.delete(
      db.measurementValues,
    )..where((v) => v.recordId.equals(id))).go();
    await (db.update(
      db.measurementRecords,
    )..where((m) => m.id.equals(id))).write(
      MeasurementRecordsCompanion(
        deleted: const Value(true),
        notes: const Value(null),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  });

  Stream<List<TrainingDay>> history(String? exercise) => db
      .customSelect(
        '''
    SELECT s.*, d.*, IFNULL(p.planned, 0) AS planned, IFNULL(l.done, 0) AS done
      FROM workout_sessions s
      JOIN scheduled_days d ON d.id = s.day_id
      LEFT JOIN (
        SELECT day_id, SUM(sets) AS planned FROM planned_exercises
         WHERE (?1 IS NULL OR exercise_id = ?1) GROUP BY day_id
      ) p ON p.day_id = s.day_id
      LEFT JOIN (
        SELECT l.day_id, COUNT(*) AS done FROM set_logs l
          JOIN planned_exercises p ON p.id = l.planned_id
         WHERE l.status = 'completed' AND (?1 IS NULL OR p.exercise_id = ?1)
         GROUP BY l.day_id
      ) l ON l.day_id = s.day_id
      WHERE (?1 IS NULL OR p.planned > 0)
      ORDER BY s.date DESC, s.updated_at DESC
    ''',
        variables: [Variable<String>(exercise)],
        readsFrom: {
          db.workoutSessions,
          db.scheduledDays,
          db.plannedExercises,
          db.setLogs,
        },
      )
      .watch()
      .asyncMap(
        (rows) => Future.wait(
          rows.map(
            (row) async => (
              session: db.workoutSessions.map(row.data),
              day: db.scheduledDays.map(row.data),
              planned: row.read<int>('planned'),
              done: row.read<int>('done'),
            ),
          ),
        ),
      );

  Stream<List<HistoricalSet>> exerciseHistory(String exercise) {
    final s = db.workoutSessions;
    final l = db.setLogs;
    final p = db.plannedExercises;
    return (db.select(l).join([
            innerJoin(s, s.dayId.equalsExp(l.dayId)),
            innerJoin(p, p.id.equalsExp(l.plannedId)),
          ])
          ..where(
            p.exerciseId.equals(exercise) &
                l.status.equalsValue(SetStatus.cleared).not(),
          )
          ..orderBy([OrderingTerm.desc(s.date), OrderingTerm.asc(l.number)]))
        .watch()
        .map(
          (rows) => [
            for (final row in rows)
              (
                session: row.readTable(s),
                log: row.readTable(l),
                plan: row.readTable(p),
              ),
          ],
        );
  }
}

double? setVolume(HistoricalSet entry) {
  final log = entry.log;
  final kg = log.kg;
  final reps = log.reps;
  if (log.status != SetStatus.completed ||
      kg == null ||
      reps == null ||
      log.loadKind == null) {
    return null;
  }
  final kind = LoadKind.values.byName(log.loadKind!);
  if (!kind.weighted) return null;
  final bilateralWeight = kind == LoadKind.dumbbellPerHand ? 2 : 1;
  final targets = Prescription.fromEncoded(entry.plan.prescription).targets;
  final repsTarget = targets
      .where((t) => t.unit == QuantityUnit.reps)
      .firstOrNull;
  if (repsTarget == null) return null;
  final sides = repsTarget.scope == QuantityScope.whole ? 1 : 2;
  return kg * bilateralWeight * reps * sides;
}

({int previous, int current})? comparableReps(List<HistoricalSet> newestFirst) {
  final recorded = newestFirst.where(
    (r) =>
        r.log.status == SetStatus.completed &&
        r.log.reps != null &&
        (r.log.loadKind == LoadKind.bodyweight.name || r.log.kg != null),
  );
  final latest = recorded.firstOrNull;
  if (latest == null) return null;
  bool matches(HistoricalSet row) =>
      row.log.loadKind == latest.log.loadKind && row.log.kg == latest.log.kg;
  final other = recorded
      .where(
        (r) => r.session.date.compareTo(latest.session.date) < 0 && matches(r),
      )
      .firstOrNull;
  if (other == null) return null;
  int best(String date) => recorded
      .where((r) => r.session.date == date && matches(r))
      .map((r) => r.log.reps!)
      .reduce((a, b) => a > b ? a : b);
  return (
    previous: best(other.session.date),
    current: best(latest.session.date),
  );
}
