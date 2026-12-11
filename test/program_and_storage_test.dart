import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tone/core/database/tone_database.dart';
import 'package:tone/features/backup/data/backup_repository.dart';
import 'package:tone/features/exercises/domain/prescription.dart';
import 'package:tone/features/progress/data/progress_repository.dart';
import 'package:tone/features/schedule/data/program_repository.dart';
import 'package:tone/features/schedule/data/program_seed.dart';
import 'package:tone/features/schedule/domain/calendar_date.dart';
import 'package:tone/features/settings/data/preferences.dart';
import 'package:tone/features/workout/data/workout_repository.dart';

final first = CalendarDate(2026, 12, 14);
const firstId = 'xerces:2026-12-14';

Future<ToneDatabase> openDb({File? file}) async {
  final db = ToneDatabase(
    file == null ? NativeDatabase.memory() : NativeDatabase(file),
  );
  final seed = decodeProgramSeed([
    File('assets/seed/xerces.v1.json').readAsStringSync(),
    File('assets/seed/xerces.es.json').readAsStringSync(),
  ]);
  await seedProgram(db, seed);
  return db;
}

void main() {
  test(
    'preserves workbook counts, deloads, alternate targets and translations',
    () async {
      final db = await openDb();
      addTearDown(db.close);
      final repo = ProgramRepository(db);
      final program = await repo.program();
      expect(program.sourceStart, first.iso);
      expect(program.sourceEnd, '2027-12-12');
      final days = await db.select(db.scheduledDays).get();
      final plans = await db.select(db.plannedExercises).get();
      expect(days, hasLength(364));
      expect(plans, hasLength(1716));
      expect(plans.map((p) => p.dayId).toSet(), hasLength(204));
      final weeks = await (db.select(
        db.programWeeks,
      )..where((w) => w.deload.equals(true))).get();
      expect(weeks.map((w) => w.number), [12, 20, 28, 36, 44, 52]);
      final original = await repo.exercises(firstId, 'en').first;
      final localized = await repo.exercises(firstId, 'es').first;
      expect(original, hasLength(7));
      expect(original.map((e) => e.plan.id), localized.map((e) => e.plan.id));
      expect(original.first.text.name, isNot(localized.first.text.name));
      expect(original.first.plan.sets, 1);
      final exercise = plans.firstWhere(
        (e) => e.exerciseId == 'heel-dig-bridge',
      );
      final targets = Prescription.fromEncoded(exercise.prescription).targets;
      expect(targets.map((t) => t.unit), [
        QuantityUnit.reps,
        QuantityUnit.seconds,
      ]);
      expect((targets.last.min, targets.last.max), (20, 30));
      final row = plans.firstWhere((e) => e.exerciseId == 'one-arm-db-row');
      expect(
        Prescription.fromEncoded(row.prescription).targets.single.scope,
        QuantityScope.side,
      );
    },
  );

  test(
    'persists optional logs and pins started dates across program shifts',
    () async {
      final folder = await Directory.systemTemp.createTemp('tone-db-test-');
      addTearDown(() => folder.delete(recursive: true));
      final file = File('${folder.path}/test.sqlite');
      var db = await openDb(file: file);
      final repo = ProgramRepository(db);
      final plan = (await repo.exercises(firstId, 'en').first).first.plan;
      final workout = WorkoutRepository(db);
      await workout.start(firstId, first);
      await workout.logSet(plan, 1, SetStatus.completed);
      final log = (await workout.sets(firstId).first).single;
      expect(log.reps, isNull);
      expect(log.kg, isNull);
      await workout.position(firstId, 2);
      await db.close();
      db = await openDb(file: file);
      addTearDown(db.close);
      expect(await db.select(db.scheduledDays).get(), hasLength(364));
      final resumed = await WorkoutRepository(db).active().first;
      expect(resumed?.position, 2);
      final shifted = await ProgramRepository(db)
          .activities(first, first.add(8), 7)
          .first;
      expect(shifted[first.iso]?.single.day.id, firstId);
      expect(shifted[first.add(7).iso], isNull);
      expect(shifted[first.add(8).iso]?.single.day.activity, 'Mobility');
      await WorkoutRepository(db).finish(firstId, first);
      final record = await ProgressRepository(db).history(null).first;
      expect(record.single.session.status, SessionStatus.partial);
      expect(record.single.done, 1);
      expect(record.single.planned, greaterThan(1));
      expect(record.single.day.id, firstId);
    },
  );

  test('round trips records, preserves newer edits and rejects inconsistent backups', () async {
    final db = await openDb();
    final target = await openDb();
    addTearDown(db.close);
    addTearDown(target.close);
    final progress = ProgressRepository(db);
    await progress.save(
      first,
      {Metric.weight: 74.5},
      id: 'fixture',
      notes: '=test',
    );
    await PreferenceStore(db).set('language', 'es');
    final repository = BackupRepository(db);
    final exported = (await repository.snapshot()).encode();
    final snapshot = BackupSnapshot.decode(exported.codeUnits);
    final restore = BackupRepository(target);
    var rollbacks = 0;
    Future<void> rollback(BackupSnapshot before) async {
      rollbacks++;
    }

    await restore.restore(snapshot, RestoreMode.replace, rollback: rollback);
    await restore.restore(snapshot, RestoreMode.merge, rollback: rollback);
    expect((await restore.snapshot()).measurements, hasLength(1));
    expect(
      (await PreferenceStore(target).watch().first).language,
      AppLanguage.es,
    );
    await ProgressRepository(target).delete('fixture');
    await restore.restore(snapshot, RestoreMode.merge, rollback: rollback);
    expect((await restore.snapshot()).visibleMeasurementCount, 0);
    expect(rollbacks, 3);
    expect(() => BackupSnapshot.decode([1, 2]), throwsFormatException);
    expect(
      () => BackupSnapshot.decode(
        exported
            .replaceFirst('"formatVersion":1', '"formatVersion":2')
            .codeUnits,
      ),
      throwsFormatException,
    );
    final bad = BackupSnapshot.decode(
      exported.replaceFirst('"xerces":1', '"xerces":2').codeUnits,
    );
    await expectLater(
      restore.restore(bad, RestoreMode.replace, rollback: rollback),
      throwsFormatException,
    );
    await expectLater(
      restore.restore(
        snapshot,
        RestoreMode.replace,
        rollback: (_) async {
          throw const FileSystemException('rollback unavailable');
        },
      ),
      throwsA(isA<FileSystemException>()),
    );
    expect((await restore.snapshot()).visibleMeasurementCount, 0);
    expect(await repository.measurementCsv(), contains("\"'=test\""));
  });

  test('civil dates are stable across spring and fall DST boundaries', () {
    expect(CalendarDate(2027, 3, 14).add(1).iso, '2027-03-15');
    expect(CalendarDate(2027, 11, 7).daysSince(CalendarDate(2027, 11, 5)), 2);
    expect(() => CalendarDate.parse('2027-02-31'), throwsFormatException);
  });
}
