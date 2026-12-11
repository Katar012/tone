import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../bootstrap/providers.dart';
import '../../../core/database/tone_database.dart';
import '../../../core/localization/formatting.dart';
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

class ProgressRepository {
  const ProgressRepository(this.db);
  final ToneDatabase db;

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
