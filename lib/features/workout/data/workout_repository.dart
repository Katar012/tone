import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../bootstrap/providers.dart';
import '../../../core/database/tone_database.dart';
import '../../exercises/domain/prescription.dart';
import '../../schedule/domain/calendar_date.dart';

final workoutRepositoryProvider = Provider(
  (ref) => WorkoutRepository(ref.watch(databaseProvider)),
);
final activeWorkoutProvider = StreamProvider(
  (ref) => ref.watch(workoutRepositoryProvider).active(),
);
final setLogsProvider = StreamProvider.autoDispose.family<List<SetLog>, String>(
  (ref, day) => ref.watch(workoutRepositoryProvider).sets(day),
);

typedef SetPerformance = ({
  int? reps,
  int? seconds,
  double? kg,
  LoadKind? loadKind,
  int? rir,
  int? knee,
  String? notes,
});

class WorkoutRepository {
  const WorkoutRepository(this.db);
  final ToneDatabase db;

  Stream<WorkoutSession?> active() =>
      (db.select(db.workoutSessions)
            ..where((s) => s.status.equalsValue(SessionStatus.active))
            ..orderBy([(s) => OrderingTerm.desc(s.updatedAt)])
            ..limit(1))
          .watchSingleOrNull();

  Stream<List<SetLog>> sets(String day) =>
      (db.select(db.setLogs)..where(
            (s) =>
                s.dayId.equals(day) &
                s.status.equalsValue(SetStatus.cleared).not(),
          ))
          .watch();

  Future<void> start(String dayId, CalendarDate date) async {
    await db
        .into(db.workoutSessions)
        .insert(
          WorkoutSessionsCompanion.insert(
            dayId: dayId,
            date: date.iso,
            status: SessionStatus.active,
            updatedAt: DateTime.now().toUtc(),
          ),
          mode: InsertMode.insertOrIgnore,
        );
  }

  Future<void> position(String day, int position) async {
    final valid =
        await (db.select(db.plannedExercises)
              ..where((p) => p.dayId.equals(day) & p.position.equals(position)))
            .getSingleOrNull();
    if (valid == null) throw ArgumentError.value(position);
    await (db.update(
      db.workoutSessions,
    )..where((s) => s.dayId.equals(day))).write(
      WorkoutSessionsCompanion(
        position: Value(position),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  Future<void> logSet(
    PlannedExercise plan,
    int number,
    SetStatus? status, {
    SetPerformance? data,
  }) => db.transaction(() async {
    if (number < 1 || number > plan.sets) throw ArgumentError.value(number);
    await db
        .into(db.setLogs)
        .insertOnConflictUpdate(
          SetLogsCompanion.insert(
            dayId: plan.dayId,
            plannedId: plan.id,
            number: number,
            status: status ?? SetStatus.cleared,
            reps: Value(data?.reps),
            seconds: Value(data?.seconds),
            kg: Value(data?.kg),
            loadKind: Value(data?.loadKind?.name),
            rir: Value(data?.rir),
            knee: Value(data?.knee),
            notes: Value(data?.notes),
            updatedAt: DateTime.now().toUtc(),
          ),
        );
    final session = await _session(plan.dayId);
    await _update(session, finish: session.status != SessionStatus.active);
  });

  Future<void> skipExercise(PlannedExercise plan) => db.transaction(() async {
    await (db.delete(db.setLogs)..where(
          (s) =>
              s.plannedId.equals(plan.id) &
              s.dayId.equals(plan.dayId) &
              s.status.equalsValue(SetStatus.cleared),
        ))
        .go();
    await db.batch((batch) {
      for (var number = 1; number <= plan.sets; number++) {
        batch.insert(
          db.setLogs,
          SetLogsCompanion.insert(
            dayId: plan.dayId,
            plannedId: plan.id,
            number: number,
            status: SetStatus.skipped,
            updatedAt: DateTime.now().toUtc(),
          ),
          mode: InsertMode.insertOrIgnore,
        );
      }
    });
    await _update(await _session(plan.dayId), finish: false);
  });

  Future<void> finish(String dayId, CalendarDate date, {bool skip = false}) =>
      db.transaction(() async {
        await start(dayId, date);
        await _update(await _session(dayId), finish: true, skip: skip);
      });

  Future<WorkoutSession> _session(String id) => (db.select(
    db.workoutSessions,
  )..where((s) => s.dayId.equals(id))).getSingle();

  Future<void> _update(
    WorkoutSession current, {
    required bool finish,
    bool skip = false,
  }) async {
    var status = current.status;
    if (finish) {
      final plans = await (db.select(
        db.plannedExercises,
      )..where((p) => p.dayId.equals(current.dayId))).get();
      final doneCount = db.setLogs.number.count();
      final countQuery = db.selectOnly(db.setLogs)
        ..addColumns([doneCount])
        ..where(
          db.setLogs.dayId.equals(current.dayId) &
              db.setLogs.status.equalsValue(SetStatus.completed),
        );
      final done = (await countQuery.getSingle()).read(doneCount)!;
      final target = plans.fold(0, (sum, plan) => sum + plan.sets);
      status = switch ((done, target)) {
        (0, 0) => skip ? SessionStatus.skipped : SessionStatus.completed,
        (0, _) => SessionStatus.skipped,
        _ => done == target ? SessionStatus.completed : SessionStatus.partial,
      };
    }
    await (db.update(
      db.workoutSessions,
    )..where((s) => s.dayId.equals(current.dayId))).write(
      WorkoutSessionsCompanion(
        status: Value(status),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }
}
