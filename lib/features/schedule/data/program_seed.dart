import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../core/database/tone_database.dart';

typedef Json = Map<String, Object?>;

List<Json> _objects(Object? raw) => (raw! as List<Object?>).cast<Json>();

({Json data, Json locale}) decodeProgramSeed(List<String> contents) => (
  data: jsonDecode(contents[0]) as Json,
  locale: jsonDecode(contents[1]) as Json,
);

Future<void> seedProgram(
  ToneDatabase db,
  ({Json data, Json locale}) seed,
) async {
  final (:data, :locale) = seed;
  final program = data['program']! as Json;
  final id = program['id']! as String;
  final version = data['formatVersion']! as int;
  if (version != 1) {
    throw const FormatException('Unsupported program seed version');
  }

  await db.transaction(() async {
    final existing = await (db.select(
      db.programs,
    )..where((p) => p.id.equals(id))).getSingleOrNull();
    if (existing != null && existing.seedVersion >= version) return;
    await db.batch((batch) {
      batch.insert(
        db.programs,
        ProgramsCompanion.insert(
          id: id,
          name: program['name']! as String,
          sourceStart: program['start']! as String,
          sourceEnd: program['end']! as String,
          seedVersion: version,
          metadata: jsonEncode({
            'progression': data['progression'],
            'guidance': data['guidance'],
            'sources': data['sources'],
            'es': locale['guidance'],
          }),
        ),
      );
      for (final week in _objects(data['weeks'])) {
        batch.insert(
          db.programWeeks,
          ProgramWeeksCompanion.insert(
            programId: id,
            number: week['number']! as int,
            phase: week['phase']! as String,
            deload: week['deload']! as bool,
          ),
        );
      }
      for (final entry in (data['routines']! as Json).entries) {
        batch.insert(
          db.routines,
          RoutinesCompanion.insert(
            programId: id,
            code: entry.key,
            prescription: jsonEncode(entry.value),
          ),
        );
      }
      for (final exercise in _objects(data['exercises'])) {
        final key = exercise['id']! as String;
        batch.insert(
          db.exerciseDefinitions,
          ExerciseDefinitionsCompanion.insert(
            id: key,
            reference: exercise['reference']! as String,
            prescription: jsonEncode({
              'targets': exercise['targets'],
              'rest': exercise['rest'],
              'load': exercise['load'],
            }),
          ),
        );
        for (final language in ['en', 'es']) {
          final text = language == 'en'
              ? exercise
              : (locale['exercises']! as Json)[key]! as Json;
          batch.insert(
            db.exerciseTranslations,
            ExerciseTranslationsCompanion.insert(
              exerciseId: key,
              locale: language,
              name: text['name']! as String,
              technique: text['technique']! as String,
              alternative: text['alternative']! as String,
            ),
          );
        }
      }
      for (final day in _objects(data['days'])) {
        final date = day['date']! as String;
        final dayId = '$id:$date';
        batch.insert(
          db.scheduledDays,
          ScheduledDaysCompanion.insert(
            id: dayId,
            programId: id,
            sourceDate: date,
            week: day['week']! as int,
            activity: day['activity']! as String,
            duration: Value(
              day['duration'] == null ? null : jsonEncode(day['duration']),
            ),
          ),
        );
        for (final plan in _objects(day['exercises'])) {
          final position = plan['order']! as int;
          batch.insert(
            db.plannedExercises,
            PlannedExercisesCompanion.insert(
              id: '$dayId:$position',
              dayId: dayId,
              exerciseId: plan['exercise']! as String,
              position: position,
              sets: plan['sets']! as int,
              prescription: jsonEncode({
                'targets': plan['targets'],
                'rest': plan['rest'],
                'load': plan['load'],
                'rir': plan['rir'],
              }),
            ),
          );
        }
      }
    });
  });
}
