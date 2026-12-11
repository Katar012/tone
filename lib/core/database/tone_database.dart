// Drift resolves column references in check() through generation.
// ignore_for_file: recursive_getters

import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

part 'tone_database.g.dart';

class Programs extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get sourceStart => text()();
  TextColumn get sourceEnd => text()();
  IntColumn get seedVersion => integer()();
  TextColumn get metadata => text()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class ProgramWeeks extends Table {
  TextColumn get programId => text().references(Programs, #id)();
  IntColumn get number => integer()();
  TextColumn get phase => text()();
  BoolColumn get deload => boolean()();
  @override
  Set<Column<Object>> get primaryKey => {programId, number};
}

@TableIndex(
  name: 'scheduled_by_source_date',
  columns: {#programId, #sourceDate},
)
class ScheduledDays extends Table {
  TextColumn get id => text()();
  TextColumn get programId => text().references(Programs, #id)();
  TextColumn get sourceDate => text()();
  IntColumn get week => integer()();
  TextColumn get activity => text()();
  TextColumn get duration => text().nullable()();
  @override
  Set<Column<Object>> get primaryKey => {id};
  @override
  List<String> get customConstraints => [
    'FOREIGN KEY (program_id, week) REFERENCES program_weeks (program_id, number)',
  ];
}

class Routines extends Table {
  TextColumn get programId => text().references(Programs, #id)();
  TextColumn get code => text()();
  TextColumn get prescription => text()();
  @override
  Set<Column<Object>> get primaryKey => {programId, code};
}

class ExerciseDefinitions extends Table {
  TextColumn get id => text()();
  TextColumn get reference => text()();
  TextColumn get prescription => text()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class ExerciseTranslations extends Table {
  TextColumn get exerciseId => text().references(ExerciseDefinitions, #id)();
  TextColumn get locale => text()();
  TextColumn get name => text()();
  TextColumn get technique => text()();
  TextColumn get alternative => text()();
  @override
  Set<Column<Object>> get primaryKey => {exerciseId, locale};
}

@TableIndex(name: 'planned_by_day', columns: {#dayId, #position})
class PlannedExercises extends Table {
  TextColumn get id => text()();
  TextColumn get dayId => text().references(ScheduledDays, #id)();
  TextColumn get exerciseId => text().references(ExerciseDefinitions, #id)();
  IntColumn get position => integer().check(position.isBiggerOrEqualValue(1))();
  IntColumn get sets => integer().check(sets.isBiggerOrEqualValue(1))();
  TextColumn get prescription => text()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

enum SessionStatus { active, completed, partial, skipped }

enum SetStatus { completed, skipped, cleared }

@TableIndex(name: 'sessions_by_date', columns: {#date})
class WorkoutSessions extends Table {
  TextColumn get dayId => text().references(ScheduledDays, #id)();
  TextColumn get date => text()();
  TextColumn get status => textEnum<SessionStatus>()();
  IntColumn get position => integer().withDefault(const Constant(1))();
  DateTimeColumn get updatedAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {dayId};
}

@TableIndex(name: 'sets_by_exercise', columns: {#plannedId})
class SetLogs extends Table {
  TextColumn get dayId =>
      text().references(WorkoutSessions, #dayId, onDelete: KeyAction.cascade)();
  TextColumn get plannedId => text().references(PlannedExercises, #id)();
  IntColumn get number => integer().check(number.isBiggerOrEqualValue(1))();
  TextColumn get status => textEnum<SetStatus>()();
  IntColumn get reps =>
      integer().nullable().check(reps.isBiggerOrEqualValue(0))();
  IntColumn get seconds =>
      integer().nullable().check(seconds.isBiggerOrEqualValue(0))();
  RealColumn get kg => real().nullable().check(kg.isBiggerOrEqualValue(0))();
  TextColumn get loadKind => text().nullable()();
  IntColumn get rir =>
      integer().nullable().check(rir.isBiggerOrEqualValue(0))();
  IntColumn get knee =>
      integer().nullable().check(knee.isBetweenValues(0, 10))();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get updatedAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {dayId, plannedId, number};
}

class MeasurementRecords extends Table {
  TextColumn get id => text()();
  TextColumn get date => text()();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get updatedAt => dateTime()();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class MeasurementValues extends Table {
  TextColumn get recordId =>
      text().references(MeasurementRecords, #id, onDelete: KeyAction.cascade)();
  TextColumn get metric => text()();
  RealColumn get value => real().check(value.isBiggerThanValue(0))();
  @override
  Set<Column<Object>> get primaryKey => {recordId, metric};
}

class UserSettings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();
  @override
  Set<Column<Object>> get primaryKey => {key};
}

class TimerStates extends Table {
  IntColumn get id => integer()();
  TextColumn get token => text()();
  TextColumn get dayId => text()();
  TextColumn get setKey => text().nullable()();
  TextColumn get status => text()();
  IntColumn get configuredSeconds => integer()();
  IntColumn get remainingMs => integer()();
  DateTimeColumn get startedAt => dateTime().nullable()();
  DateTimeColumn get deadline => dateTime().nullable()();
  BoolColumn get nativeAlert => boolean()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class CalendarTags extends Table {
  TextColumn get date => text()();
  TextColumn get label => text().nullable()();
  DateTimeColumn get updatedAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {date};
}

@DriftDatabase(
  tables: [
    Programs,
    ProgramWeeks,
    ScheduledDays,
    Routines,
    ExerciseDefinitions,
    ExerciseTranslations,
    PlannedExercises,
    WorkoutSessions,
    SetLogs,
    MeasurementRecords,
    MeasurementValues,
    UserSettings,
    TimerStates,
    CalendarTags,
  ],
)
class ToneDatabase extends _$ToneDatabase {
  ToneDatabase(super.executor);

  factory ToneDatabase.onDevice() => ToneDatabase(
    LazyDatabase(() async {
      final directory = await getApplicationSupportDirectory();
      await directory.create(recursive: true);
      return NativeDatabase.createInBackground(
        File(p.join(directory.path, 'tone.sqlite')),
      );
    }),
  );

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from < 2) await m.createTable(calendarTags);
    },
    beforeOpen: (_) => customStatement('PRAGMA foreign_keys = ON'),
  );
}
