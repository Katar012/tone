import '../../../core/database/tone_database.dart';
import '../../schedule/domain/calendar_date.dart';

enum Appearance { dark, light, system }

enum AppLanguage { system, en, es }

enum UnitSystem { metric, imperial }

const defaultCacheMb = 32;
const supportedCacheMb = [32, 64, 128];

final class Preferences {
  const Preferences({
    this.appearance = Appearance.dark,
    this.language = AppLanguage.system,
    this.units = UnitSystem.metric,
    this.sound = true,
    this.vibrate = true,
    this.autoRest = false,
    this.defaultRest,
    this.programStart,
    this.cacheMb = defaultCacheMb,
    this.timerPermissionsAsked = false,
  });

  factory Preferences.fromRows(Iterable<UserSetting> rows) {
    final data = {for (final row in rows) row.key: row.value};
    final start = data['programStart'];
    return Preferences(
      appearance: Appearance.values.byName(data['appearance'] ?? 'dark'),
      language: AppLanguage.values.byName(data['language'] ?? 'system'),
      units: UnitSystem.values.byName(data['units'] ?? 'metric'),
      sound: data['sound'] != 'false',
      vibrate: data['vibrate'] != 'false',
      autoRest: data['autoRest'] == 'true',
      defaultRest: int.tryParse(data['defaultRest'] ?? ''),
      programStart: start == null ? null : CalendarDate.parse(start),
      cacheMb: int.tryParse(data['cacheMb'] ?? '') ?? defaultCacheMb,
      timerPermissionsAsked: data['timerPermissionsAsked'] == 'true',
    );
  }

  final Appearance appearance;
  final AppLanguage language;
  final UnitSystem units;
  final bool sound, vibrate, autoRest;
  final int? defaultRest;
  final int cacheMb;
  final CalendarDate? programStart;
  final bool timerPermissionsAsked;
}

class PreferenceStore {
  const PreferenceStore(this.db);
  final ToneDatabase db;

  Stream<Preferences> watch() =>
      db.select(db.userSettings).watch().map(Preferences.fromRows);

  Future<void> set(String key, String? value) async {
    if (value == null) {
      await (db.delete(db.userSettings)..where((s) => s.key.equals(key))).go();
    } else {
      await db
          .into(db.userSettings)
          .insertOnConflictUpdate(UserSetting(key: key, value: value));
    }
  }
}
