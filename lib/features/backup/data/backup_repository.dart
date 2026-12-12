import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../bootstrap/providers.dart';
import '../../../core/database/tone_database.dart';
import '../../exercises/domain/prescription.dart';
import '../../progress/data/progress_repository.dart';
import '../../schedule/data/program_repository.dart';
import '../../schedule/domain/calendar_date.dart';
import '../../settings/data/preferences.dart';
import '../../timer/application/rest_timer.dart';

final backupRepositoryProvider = Provider(
  (ref) => BackupRepository(ref.watch(databaseProvider)),
);

const _serializer = ValueSerializer.defaults(
  serializeDateTimeValuesAsString: true,
);
const maxBackupBytes = 16 * 1024 * 1024;
const toneVersion = '2.0.0';
typedef _Json = Map<String, Object?>;
typedef CustomRoutineEntry = ({
  String exercise,
  String en,
  String es,
  int sets,
  int reps,
  bool side,
});
const _custom = ProgramRepository.customProgramId;

CustomRoutineEntry _decodeCustom(_Json row) {
  final entry = (
    exercise: row['exercise']! as String,
    en: row['en']! as String,
    es: row['es']! as String,
    sets: row['sets']! as int,
    reps: row['reps']! as int,
    side: row['side']! as bool,
  );
  _expect(
    RegExp(r'^wger-[1-9][0-9]{0,8}$').hasMatch(entry.exercise) &&
        [
          entry.en,
          entry.es,
        ].every((s) => s.trim().isNotEmpty && s.length <= 200) &&
        entry.sets >= 1 &&
        entry.sets <= 30 &&
        entry.reps >= 1 &&
        entry.reps <= 200,
  );
  return entry;
}

class BackupSnapshot {
  const BackupSnapshot._({
    required this.programs,
    required this.sessions,
    required this.sets,
    required this.measurements,
    required this.values,
    required this.settings,
    required this.tags,
    required this.routines,
  });

  final Map<String, int> programs;
  final List<WorkoutSession> sessions;
  final List<SetLog> sets;
  final List<MeasurementRecord> measurements;
  final List<MeasurementValue> values;
  final List<UserSetting> settings;
  final List<CalendarTag> tags;
  final Map<String, List<CustomRoutineEntry>> routines;

  int get visibleSetCount =>
      sets.where((s) => s.status != SetStatus.cleared).length;
  int get visibleMeasurementCount =>
      measurements.where((m) => !m.deleted).length;

  String encode() => jsonEncode({
    'format': 'tone-backup',
    'formatVersion': 1,
    'schemaVersion': 2,
    'appVersion': toneVersion,
    'exportedAt': DateTime.now().toUtc().toIso8601String(),
    'data': {
      'programs': programs,
      'workoutSessions': sessions
          .map((r) => r.toJson(serializer: _serializer))
          .toList(),
      'setLogs': sets.map((r) => r.toJson(serializer: _serializer)).toList(),
      'measurements': measurements
          .map((r) => r.toJson(serializer: _serializer))
          .toList(),
      'measurementValues': values.map((r) => r.toJson()).toList(),
      'settings': settings.map((r) => r.toJson()).toList(),
      'calendarTags': tags
          .map((r) => r.toJson(serializer: _serializer))
          .toList(),
      'customRoutines': {
        for (final day in routines.entries)
          day.key: [
            for (final e in day.value)
              {
                'exercise': e.exercise,
                'en': e.en,
                'es': e.es,
                'sets': e.sets,
                'reps': e.reps,
                'side': e.side,
              },
          ],
      },
    },
  });

  static BackupSnapshot decode(List<int> bytes) {
    if (bytes.length > maxBackupBytes) {
      throw const FormatException('Backup too large');
    }
    try {
      final root = jsonDecode(utf8.decode(bytes)) as _Json;
      _expect(
        root['format'] == 'tone-backup' &&
            root['formatVersion'] == 1 &&
            (root['schemaVersion'] == 1 || root['schemaVersion'] == 2),
      );
      _expect(_isUtcTimestamp(root['exportedAt']));
      final data = root['data']! as _Json;
      List<T> records<T>(
        String key,
        T Function(_Json) parse, {
        bool timestamp = false,
      }) => [
        for (final row in (data[key]! as List<Object?>).cast<_Json>())
          if (!timestamp || _isUtcTimestamp(row['updatedAt']))
            parse(row)
          else
            throw const FormatException('Invalid record timestamp'),
      ];
      final rawPrograms = data['programs']! as _Json;
      final rawRoutines = data['customRoutines'] as _Json? ?? const {};
      final snapshot = BackupSnapshot._(
        programs: {for (final p in rawPrograms.entries) p.key: p.value! as int},
        sessions: records(
          'workoutSessions',
          WorkoutSession.fromJson,
          timestamp: true,
        ),
        sets: records('setLogs', SetLog.fromJson, timestamp: true),
        measurements: records(
          'measurements',
          MeasurementRecord.fromJson,
          timestamp: true,
        ),
        values: records('measurementValues', MeasurementValue.fromJson),
        settings: records('settings', UserSetting.fromJson),
        tags: data['calendarTags'] == null
            ? []
            : records('calendarTags', CalendarTag.fromJson, timestamp: true),
        routines: {
          for (final row in rawRoutines.entries)
            row.key: (row.value! as List<Object?>)
                .cast<_Json>()
                .map(_decodeCustom)
                .toList(),
        },
      );
      snapshot._validateRecords();
      return snapshot;
    } on TypeError {
      throw const FormatException('Invalid backup structure');
    } on ArgumentError {
      throw const FormatException('Invalid backup value');
    }
  }

  void _validateRecords() {
    final sessionById = {for (final s in sessions) s.dayId: s};
    final measurementById = {for (final m in measurements) m.id: m};
    _expect(
      sessionById.length == sessions.length &&
          measurementById.length == measurements.length &&
          settings.map((s) => s.key).toSet().length == settings.length,
    );
    _expect(
      programs.entries.every(
        (p) =>
            const {ProgramRepository.id, _custom}.contains(p.key) &&
            p.value == 1,
      ),
    );
    _expect(routines.isEmpty || programs.containsKey(_custom));
    _expect(tags.map((tag) => tag.date).toSet().length == tags.length);
    for (final tag in tags) {
      final date = CalendarDate.parse(tag.date);
      _expect(
        date.year >= 1900 &&
            date.year <= 2200 &&
            (tag.label?.length ?? 0) <= 40,
      );
    }
    for (final day in routines.entries) {
      final date = CalendarDate.parse(day.key);
      _expect(
        date.year >= 1900 &&
            date.year <= 2200 &&
            day.value.isNotEmpty &&
            day.value.length <= 99,
      );
    }
    for (final s in sessions) {
      CalendarDate.parse(s.date);
      _expect(s.position > 0);
    }
    final setIds = <(String, String, int)>{};
    for (final s in sets) {
      final kind = s.loadKind == null
          ? null
          : LoadKind.values.byName(s.loadKind!);
      _expect(
        sessionById.containsKey(s.dayId) &&
            setIds.add((s.dayId, s.plannedId, s.number)) &&
            s.number > 0 &&
            _within(s.reps, 86400) &&
            _within(s.seconds, 86400) &&
            _within(s.rir, 86400) &&
            _within(s.knee, 10) &&
            (s.kg == null ||
                (s.kg!.isFinite && s.kg! >= 0 && kind?.weighted == true)) &&
            (s.notes?.length ?? 0) <= 1000,
      );
    }
    final measured = <(String, String)>{};
    final populated = <String>{};
    for (final value in values) {
      _expect(
        measurementById[value.recordId]?.deleted == false &&
            measured.add((value.recordId, value.metric)) &&
            Metric.values.byName(value.metric) != Metric.bmi &&
            value.value.isFinite &&
            value.value > 0,
      );
      populated.add(value.recordId);
    }
    for (final m in measurements) {
      final date = CalendarDate.parse(m.date);
      _expect(
        date.year >= 1900 &&
            date.year <= 2200 &&
            m.id.isNotEmpty &&
            m.id.length <= 80 &&
            (m.notes?.length ?? 0) <= 1000 &&
            (m.deleted || populated.contains(m.id)),
      );
    }
    for (final s in settings) {
      final value = s.value;
      _expect(switch (s.key) {
        'appearance' => Appearance.values.any((a) => a.name == value),
        'language' => AppLanguage.values.any((a) => a.name == value),
        'units' => UnitSystem.values.any((a) => a.name == value),
        'cacheMb' => supportedCacheMb.any((mb) => '$mb' == value),
        'sound' ||
        'vibrate' ||
        'autoRest' => value == 'true' || value == 'false',
        'defaultRest' =>
          (int.tryParse(value) ?? 0) >= 1 &&
              _within(int.tryParse(value), maxRestSeconds),
        'programStart' =>
          CalendarDate.parse(value).year >= 1900 &&
              CalendarDate.parse(value).year <= 2200,
        _ => false,
      });
    }
  }
}

bool _within(int? number, int max) =>
    number == null || (number >= 0 && number <= max);
bool _isUtcTimestamp(Object? value) =>
    value is String && value.endsWith('Z') && DateTime.tryParse(value) != null;

void _expect(bool condition) {
  if (!condition) throw const FormatException('Inconsistent backup');
}

enum RestoreMode { merge, replace }

class BackupRepository {
  const BackupRepository(this.db);
  final ToneDatabase db;

  Future<BackupSnapshot> snapshot() => db.transaction(_snapshot);

  Future<BackupSnapshot> _snapshot() async => BackupSnapshot._(
    programs: {
      for (final row in await db.select(db.programs).get())
        row.id: row.seedVersion,
    },
    sessions: await db.select(db.workoutSessions).get(),
    sets: await db.select(db.setLogs).get(),
    measurements: await db.select(db.measurementRecords).get(),
    values: await db.select(db.measurementValues).get(),
    settings: (await db.select(db.userSettings).get())
        .where((row) => row.key != 'timerPermissionsAsked')
        .toList(growable: false),
    tags: await db.select(db.calendarTags).get(),
    routines: await _readRoutines(),
  );

  Future<Map<String, List<CustomRoutineEntry>>> _readRoutines() async {
    final plan = db.plannedExercises;
    final day = db.scheduledDays;
    final en = db.alias(db.exerciseTranslations, 'en');
    final es = db.alias(db.exerciseTranslations, 'es');
    final rows =
        await (db.select(plan).join([
                innerJoin(day, plan.dayId.equalsExp(day.id)),
                innerJoin(
                  en,
                  en.exerciseId.equalsExp(plan.exerciseId) &
                      en.locale.equals('en'),
                ),
                innerJoin(
                  es,
                  es.exerciseId.equalsExp(plan.exerciseId) &
                      es.locale.equals('es'),
                ),
              ])
              ..where(day.programId.equals(_custom))
              ..orderBy([OrderingTerm.asc(plan.position)]))
            .get();
    final routines = <String, List<CustomRoutineEntry>>{};
    for (final row in rows) {
      final p = row.readTable(plan);
      final target = Prescription.fromEncoded(p.prescription).targets.single;
      (routines[row.readTable(day).sourceDate] ??= []).add((
        exercise: p.exerciseId,
        en: row.readTable(en).name,
        es: row.readTable(es).name,
        sets: p.sets,
        reps: target.min,
        side: target.scope == QuantityScope.side,
      ));
    }
    return routines;
  }

  Future<void> validateReferences(
    BackupSnapshot incoming, {
    bool beforeImport = false,
  }) async {
    final available = {
      for (final row in await db.select(db.programs).get())
        row.id: row.seedVersion,
    };
    final awaitingDefaultPlan =
        beforeImport &&
        incoming.programs.containsKey(ProgramRepository.id) &&
        !available.containsKey(ProgramRepository.id);
    final custom = {
      for (final date in incoming.routines.keys)
        '$_custom:$date': incoming.routines[date]!,
    };
    final dayIds = incoming.sessions
        .where(
          (s) =>
              !s.dayId.startsWith('$_custom:') &&
              !(awaitingDefaultPlan &&
                  s.dayId.startsWith('${ProgramRepository.id}:')),
        )
        .map((s) => s.dayId)
        .toSet();
    final days = await (db.select(
      db.scheduledDays,
    )..where((day) => day.id.isIn(dayIds))).get();
    _expect(
      days.length == dayIds.length &&
          days.every((d) => incoming.programs.containsKey(d.programId)),
    );
    final plans = await (db.select(
      db.plannedExercises,
    )..where((p) => p.dayId.isIn(dayIds))).get();
    final plannedById = {for (final plan in plans) plan.id: plan};
    final lastPosition = <String, int>{};
    for (final p in plans) {
      if (p.position > (lastPosition[p.dayId] ?? 0)) {
        lastPosition[p.dayId] = p.position;
      }
    }
    _expect(
      incoming.sessions
          .where((s) => dayIds.contains(s.dayId))
          .every((s) => s.position <= (lastPosition[s.dayId] ?? 1)),
    );
    for (final s in incoming.sessions.where(
      (s) => s.dayId.startsWith('$_custom:'),
    )) {
      final plans = custom[s.dayId];
      _expect(
        plans != null &&
            s.position <= plans.length &&
            s.dayId == '$_custom:${s.date}',
      );
    }
    for (final s in incoming.sets) {
      if (s.dayId.startsWith('$_custom:')) {
        final plans = custom[s.dayId]!;
        final position = int.tryParse(s.plannedId.split(':').last) ?? 0;
        _expect(
          position > 0 &&
              position <= plans.length &&
              s.plannedId == '${s.dayId}:$position' &&
              s.number <= plans[position - 1].sets,
        );
        continue;
      }
      if (awaitingDefaultPlan &&
          s.dayId.startsWith('${ProgramRepository.id}:')) {
        continue;
      }
      final plan = plannedById[s.plannedId];
      _expect(plan != null && s.dayId == plan.dayId && s.number <= plan.sets);
    }
  }

  Future<void> restore(
    BackupSnapshot incoming,
    RestoreMode mode, {
    required Future<void> Function(BackupSnapshot) rollback,
  }) => db.transaction(() async {
    final before = await _snapshot();
    if (incoming.programs.containsKey(ProgramRepository.id) &&
        !before.programs.containsKey(ProgramRepository.id)) {
      await importDefaultPlan(db);
    }
    await validateReferences(incoming);
    final merge = mode == RestoreMode.merge;
    if (merge) {
      for (final day in incoming.routines.entries) {
        final local = before.routines[day.key];
        // Date/position identifies each set; never merge differing prescriptions at that position.
        _expect(
          local == null ||
              (local.length == day.value.length &&
                  local.indexed.every((entry) {
                    final (index, existing) = entry;
                    final other = day.value[index];
                    return existing.exercise == other.exercise &&
                        existing.sets == other.sets &&
                        existing.reps == other.reps &&
                        existing.side == other.side;
                  })),
        );
      }
    }
    await rollback(before);
    final sessions = merge
        ? {for (final s in before.sessions) s.dayId: s.updatedAt}
        : const <String, DateTime>{};
    final sets = merge
        ? {
            for (final s in before.sets)
              (s.dayId, s.plannedId, s.number): s.updatedAt,
          }
        : const <(String, String, int), DateTime>{};
    final measured = merge
        ? {for (final m in before.measurements) m.id: m.updatedAt}
        : const <String, DateTime>{};
    final accepted = incoming.measurements
        .where((m) => _newer(m.updatedAt, measured[m.id]))
        .toList();
    final acceptedIds = accepted.map((m) => m.id).toSet();
    if (!merge) {
      await db.delete(db.workoutSessions).go();
      await db.delete(db.measurementRecords).go();
      await db.delete(db.userSettings).go();
      await db.delete(db.calendarTags).go();
      await _removeProgram(_custom);
      if (!incoming.programs.containsKey(ProgramRepository.id)) {
        await _removeProgram(ProgramRepository.id);
      }
    }
    final program = ProgramRepository(db);
    for (final day in incoming.routines.entries) {
      if (merge && before.routines.containsKey(day.key)) continue;
      for (final exercise in day.value) {
        await program.addCustomExercise(
          date: CalendarDate.parse(day.key),
          exerciseId: exercise.exercise,
          source:
              'https://wger.de/en/exercise/${exercise.exercise.substring(5)}/view/',
          english: exercise.en,
          spanish: exercise.es,
          sets: exercise.sets,
          reps: exercise.reps,
          perSide: exercise.side,
        );
      }
    }
    final tags = merge
        ? {for (final tag in before.tags) tag.date: tag.updatedAt}
        : const <String, DateTime>{};
    if (acceptedIds.isNotEmpty) {
      await (db.delete(
        db.measurementValues,
      )..where((v) => v.recordId.isIn(acceptedIds))).go();
    }
    await db.batch((batch) {
      batch.insertAllOnConflictUpdate(
        db.workoutSessions,
        incoming.sessions.where((s) => _newer(s.updatedAt, sessions[s.dayId])),
      );
      batch.insertAllOnConflictUpdate(
        db.setLogs,
        incoming.sets.where(
          (s) => _newer(s.updatedAt, sets[(s.dayId, s.plannedId, s.number)]),
        ),
      );
      batch.insertAllOnConflictUpdate(db.measurementRecords, accepted);
      batch.insertAll(
        db.measurementValues,
        incoming.values.where((v) => acceptedIds.contains(v.recordId)),
      );
      batch.insertAll(
        db.userSettings,
        incoming.settings,
        mode: InsertMode.insertOrIgnore,
      );
      batch.insertAllOnConflictUpdate(
        db.calendarTags,
        incoming.tags.where((tag) => _newer(tag.updatedAt, tags[tag.date])),
      );
    });
    final problems = await db.customSelect('PRAGMA foreign_key_check').get();
    _expect(problems.isEmpty);
  });

  Future<void> _removeProgram(String id) async {
    final days = db.selectOnly(db.scheduledDays)
      ..addColumns([db.scheduledDays.id])
      ..where(db.scheduledDays.programId.equals(id));
    await (db.delete(
      db.plannedExercises,
    )..where((p) => p.dayId.isInQuery(days))).go();
    await (db.delete(
      db.scheduledDays,
    )..where((d) => d.programId.equals(id))).go();
    await (db.delete(db.routines)..where((r) => r.programId.equals(id))).go();
    await (db.delete(
      db.programWeeks,
    )..where((w) => w.programId.equals(id))).go();
    await (db.delete(db.programs)..where((p) => p.id.equals(id))).go();
  }

  Future<String> measurementCsv() async {
    final backup = await snapshot();
    final records = {
      for (final row in backup.measurements.where((m) => !m.deleted))
        row.id: row,
    };
    return _csv([
      ['id', 'date', 'metric', 'value', 'unit', 'notes'],
      for (final v in backup.values)
        if (records[v.recordId] case final row?)
          [
            row.id,
            row.date,
            v.metric,
            v.value,
            v.metric == Metric.weight.name ? 'kg' : 'cm',
            row.notes,
          ],
    ]);
  }

  Future<String> workoutCsv() async {
    final backup = await snapshot();
    final logs = <String, List<SetLog>>{};
    for (final row in backup.sets.where((s) => s.status != SetStatus.cleared)) {
      (logs[row.dayId] ??= []).add(row);
    }
    final exercises = await (db.select(
      db.plannedExercises,
    )..where((p) => p.dayId.isIn(logs.keys))).get();
    final planIds = {for (final p in exercises) p.id: p.exerciseId};
    return _csv([
      [
        'day_id',
        'date',
        'session_status',
        'exercise_id',
        'set_number',
        'set_status',
        'reps',
        'seconds',
        'kg',
        'load_convention',
        'rir',
        'knee_0_10',
        'notes',
      ],
      for (final s in backup.sessions)
        if (logs[s.dayId] case final records?)
          for (final row in records)
            [
              s.dayId,
              s.date,
              s.status.name,
              planIds[row.plannedId],
              row.number,
              row.status.name,
              row.reps,
              row.seconds,
              row.kg,
              row.loadKind,
              row.rir,
              row.knee,
              row.notes,
            ]
        else
          [s.dayId, s.date, s.status.name, ...List<Object?>.filled(10, null)],
    ]);
  }
}

bool _newer(DateTime incoming, DateTime? local) =>
    local == null || incoming.isAfter(local);

String _csv(List<List<Object?>> rows) {
  final lines = [
    for (final row in rows)
      row
          .map((cell) {
            if (cell == null) return '';
            var text = cell.toString();
            // Prevent spreadsheet formula interpretation of arbitrary notes.
            if (RegExp(r'^\s*[=+\-@]|^[\t\r\n]').hasMatch(text)) {
              text = "'$text";
            }
            return '"${text.replaceAll('"', '""')}"';
          })
          .join(','),
  ];
  return '${lines.join('\r\n')}\r\n';
}
