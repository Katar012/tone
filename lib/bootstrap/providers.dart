import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/database/tone_database.dart';
import '../features/schedule/data/program_seed.dart';
import '../features/settings/data/preferences.dart';

final databaseProvider = Provider<ToneDatabase>((ref) {
  final db = ToneDatabase.onDevice();
  ref.onDispose(() => unawaited(db.close()));
  return db;
});

Future<void> importDefaultPlan(ToneDatabase db) async {
  final contents = await Future.wait([
    rootBundle.loadString('assets/seed/training-plan.v1.json'),
    rootBundle.loadString('assets/seed/training-plan.es.json'),
  ]);
  final seed = await compute(decodeProgramSeed, contents);
  await seedProgram(db, seed);
}

final preferenceStoreProvider = Provider(
  (ref) => PreferenceStore(ref.watch(databaseProvider)),
);
final preferencesProvider = StreamProvider(
  (ref) => ref.watch(preferenceStoreProvider).watch(),
);
