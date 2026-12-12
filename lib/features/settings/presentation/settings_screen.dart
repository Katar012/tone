import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../bootstrap/providers.dart';
import '../../../design_system/components/feedback.dart';
import '../../../design_system/components/screen.dart';
import '../../../design_system/theme/tone_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../backup/data/backup_repository.dart' show toneVersion;
import '../../backup/presentation/backup_settings.dart';
import '../../exercises/data/exercise_media_cache.dart';
import '../../exercises/data/exercise_media_catalog.dart';
import '../../schedule/data/program_repository.dart';
import '../../schedule/presentation/schedule_screen.dart';
import '../../timer/data/rest_alerts.dart';
import '../../timer/presentation/rest_timer_panel.dart';
import '../data/preferences.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(preferencesProvider);
    final dates = ref.watch(calendarProvider).value;
    final store = ref.watch(preferenceStoreProvider);
    final dark = Theme.of(context).brightness == Brightness.dark;
    Future<void> update(String key, String? value) =>
        saveAction(context, () => store.set(key, value));

    return ToneScreen(
      title: l10n.settings,
      settings: false,
      body: state.when(
        loading: () => const ToneLoading(),
        error: (_, _) => Center(child: EmptyState(l10n.couldNotLoad)),
        data: (prefs) => InsetList(
          children: [
            SettingsSection(
              title: l10n.personalization,
              children: [
                _SettingChoice(
                  label: l10n.appearance,
                  value: prefs.appearance.name,
                  options: {
                    'dark': l10n.dark,
                    'light': l10n.light,
                    'system': l10n.system,
                  },
                  onChanged: (value) => update('appearance', value),
                ),
                _SettingChoice(
                  label: l10n.language,
                  value: prefs.language.name,
                  options: {
                    'system': l10n.system,
                    'en': l10n.english,
                    'es': l10n.spanish,
                  },
                  onChanged: (value) => update('language', value),
                ),
                _SettingChoice(
                  label: l10n.units,
                  value: prefs.units.name,
                  options: {'metric': l10n.metric, 'imperial': l10n.imperial},
                  onChanged: (value) => update('units', value),
                ),
              ],
            ),
            SettingsSection(
              title: l10n.plan,
              children: [
                if (dates != null && dates.imported)
                  ListTile(
                    title: Text(l10n.programStart),
                    subtitle: Text(
                      dates.start.format(DateFormat.yMMMd(l10n.localeName)),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () async {
                      final chosen = await selectCalendarDate(
                        context,
                        dates.start,
                        dates,
                      );
                      if (chosen != null &&
                          chosen != dates.start &&
                          context.mounted &&
                          await confirmAction(context, l10n.moveStartConfirm) &&
                          context.mounted) {
                        await update('programStart', chosen.iso);
                      }
                    },
                  ),
                if (dates != null && !dates.imported)
                  ListTile(
                    title: Text(l10n.importDefaultPlan),
                    onTap: () async {
                      if (await confirmAction(
                            context,
                            l10n.importDefaultPlanConfirm,
                          ) &&
                          context.mounted) {
                        await saveAction(context, () async {
                          await importDefaultPlan(ref.read(databaseProvider));
                          if (context.mounted) {
                            showMessage(context, l10n.programImported);
                          }
                        });
                      }
                    },
                  ),
                if (dates != null && dates.imported)
                  ListTile(
                    title: Text(l10n.programDates),
                    subtitle: Text(_dateRange(dates, l10n.localeName)),
                  ),
              ],
            ),
            SettingsSection(
              title: l10n.timer,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.timerSound),
                  value: prefs.sound,
                  onChanged: (value) => update('sound', '$value'),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.timerVibration),
                  value: prefs.vibrate,
                  onChanged: (value) => update('vibrate', '$value'),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.autoTimer),
                  value: prefs.autoRest,
                  onChanged: (value) => update('autoRest', '$value'),
                ),
                ListTile(
                  title: Text(l10n.defaultTimer),
                  subtitle: Text(
                    prefs.defaultRest == null
                        ? l10n.prescribedRest
                        : l10n.secondsValue('${prefs.defaultRest}'),
                  ),
                  onTap: () async {
                    final seconds = await pickRestSeconds(
                      context,
                      prefs.defaultRest ?? 60,
                      allowDefault: true,
                    );
                    if (seconds != null && context.mounted) {
                      await update(
                        'defaultRest',
                        seconds == 0 ? null : '$seconds',
                      );
                    }
                  },
                ),
                ListTile(
                  title: Text(l10n.timerPermissions),
                  onTap: () async {
                    if (await confirmAction(
                          context,
                          l10n.timerPermissionInfo,
                        ) &&
                        context.mounted) {
                      await saveAction(
                        context,
                        ref.read(restAlertsProvider).requestPermissions,
                      );
                    }
                  },
                ),
              ],
            ),
            const BackupSettings(),
            if (remoteExerciseMediaEnabled) ...[
              SettingsSection(
                title: l10n.exerciseMedia,
                children: [
                  _SettingChoice(
                    label: l10n.cacheLimit,
                    value: '${prefs.cacheMb}',
                    options: {
                      for (final size in supportedCacheMb) '$size': '$size MB',
                    },
                    onChanged: (value) async {
                      await update('cacheMb', value);
                      if (context.mounted) {
                        await saveAction(
                          context,
                          ref.read(exerciseMediaCacheProvider).trim,
                        );
                      }
                    },
                  ),
                  ListTile(
                    title: Text(l10n.clearCache),
                    onTap: () async {
                      await saveAction(context, () async {
                        await ref.read(exerciseMediaCacheProvider).clear();
                        if (context.mounted) {
                          showMessage(context, l10n.cacheCleared);
                        }
                      });
                    },
                  ),
                ],
              ),
            ],
            SettingsSection(
              title: l10n.about,
              children: [
                ListTile(
                  title: Text(l10n.attribution),
                  onTap: () => showLicensePage(
                    context: context,
                    applicationName: 'TONE',
                    applicationVersion: toneVersion,
                    applicationIcon: SvgPicture.asset(
                      dark
                          ? 'assets/branding/tone-logo-white.svg'
                          : 'assets/branding/tone-logo-black.svg',
                      width: 86,
                      semanticsLabel: 'TONE',
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _dateRange(ProgramCalendar dates, String locale) {
    final format = DateFormat.yMMMd(locale);
    return '${dates.start.format(format)} – ${dates.end.format(format)}';
  }
}

class _SettingChoice extends StatelessWidget {
  const _SettingChoice({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });
  final String label, value;
  final Map<String, String> options;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => ListTile(
    title: Text(label),
    subtitle: Text(options[value]!),
    trailing: const Icon(Icons.chevron_right),
    onTap: () async {
      final selected = await showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        builder: (context) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final option in options.entries)
                  ListTile(
                    title: Text(option.value),
                    trailing: value == option.key
                        ? const Icon(Icons.check)
                        : null,
                    selected: value == option.key,
                    onTap: () => Navigator.pop(context, option.key),
                  ),
              ],
            ),
          ),
        ),
      );
      if (selected != null && context.mounted) onChanged(selected);
    },
  );
}
