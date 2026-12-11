import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../bootstrap/providers.dart';
import '../../../core/database/tone_database.dart';
import '../../../core/localization/formatting.dart';
import '../../../design_system/components/feedback.dart';
import '../../../design_system/components/screen.dart';
import '../../../design_system/theme/tone_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../exercises/domain/prescription.dart';
import '../../exercises/presentation/exercise_demo.dart';
import '../../schedule/data/program_repository.dart';
import '../../schedule/domain/calendar_date.dart';
import '../../schedule/presentation/schedule_screen.dart';
import '../../settings/data/preferences.dart';
import '../../timer/application/rest_timer.dart';
import '../../timer/presentation/rest_timer_panel.dart';
import '../data/workout_repository.dart';
import 'set_editor.dart';

class WorkoutScreen extends ConsumerWidget {
  const WorkoutScreen({this.day, super.key});
  final String? day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final calendar = ref.watch(calendarProvider);
    return ToneScreen(
      title: l10n.workout,
      body: calendar.when(
        loading: () => const ToneLoading(),
        error: (_, _) => Center(child: EmptyState(l10n.couldNotLoad)),
        data: (dates) {
          final active = ref.watch(activeWorkoutProvider);
          if (day == null && active.isLoading) return const ToneLoading();
          final selected = day ?? active.value?.dayId;
          if (selected != null) {
            return _WorkoutDay(
              key: ValueKey(selected),
              id: selected,
              offset: dates.offset,
            );
          }
          final today = CalendarDate.fromLocal(DateTime.now());
          final days = ref.watch(
            scheduleRangeProvider((
              first: today,
              last: today,
              offset: dates.offset,
            )),
          );
          return days.when(
            loading: () => const ToneLoading(),
            error: (_, _) => Center(child: EmptyState(l10n.couldNotLoad)),
            data: (entries) {
              final activities = entries[today.iso];
              return activities == null || activities.isEmpty
                  ? InsetList(
                      children: [
                        EmptyState(l10n.noPlan),
                        TextButton(
                          onPressed: () => context.go('/schedule'),
                          child: Text(l10n.schedule),
                        ),
                      ],
                    )
                  : _WorkoutDay(
                      id: activities.last.day.id,
                      offset: dates.offset,
                    );
            },
          );
        },
      ),
    );
  }
}

class _WorkoutDay extends ConsumerStatefulWidget {
  const _WorkoutDay({required this.id, required this.offset, super.key});
  final String id;
  final int offset;

  @override
  ConsumerState<_WorkoutDay> createState() => _WorkoutDayState();
}

class _WorkoutDayState extends ConsumerState<_WorkoutDay> {
  bool busy = false;
  int preview = 1;

  Future<void> write(Future<void> Function(WorkoutRepository) action) async {
    if (busy) return;
    setState(() => busy = true);
    final repository = ref.read(workoutRepositoryProvider);
    try {
      await saveAction(context, () => action(repository));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final activity = ref.watch(scheduledDayProvider(widget.id));
    final plans = ref.watch(
      exercisePlansProvider((day: widget.id, locale: language)),
    );
    final logs = ref.watch(setLogsProvider(widget.id));
    if (activity.hasError || plans.hasError || logs.hasError) {
      return Center(child: EmptyState(l10n.couldNotLoad));
    }
    if (activity.isLoading || plans.isLoading || logs.isLoading) {
      return const ToneLoading();
    }
    final entry = activity.value;
    final exercises = plans.requireValue;
    if (entry == null) return InsetList(children: [EmptyState(l10n.noPlan)]);

    final session = entry.session;
    final date = session == null
        ? CalendarDate.parse(entry.day.sourceDate).add(widget.offset)
        : CalendarDate.parse(session.date);
    final active = session?.status == SessionStatus.active;
    final theme = Theme.of(context);
    final position = (session?.position ?? preview).clamp(
      1,
      exercises.isEmpty ? 1 : exercises.length,
    );
    final exercise = exercises.isEmpty ? null : exercises[position - 1];
    final logBySet = {
      for (final log in logs.requireValue)
        if (log.plannedId == exercise?.plan.id) log.number: log,
    };
    final nextSet = exercise == null
        ? null
        : _nextSet(exercise.plan.sets, logBySet);
    final units = ref.watch(
      preferencesProvider.select(
        (state) => state.value?.units ?? UnitSystem.metric,
      ),
    );
    final rest = ref.watch(
      preferencesProvider.select(
        (state) => (
          auto: state.value?.autoRest ?? false,
          seconds: state.value?.defaultRest,
        ),
      ),
    );
    final prescription = exercise == null
        ? null
        : Prescription.fromEncoded(exercise.plan.prescription);
    final restSeconds = rest.seconds ?? prescription?.rest.min ?? 60;
    final timer = ref.read(restTimerProvider.notifier);
    Future<void> autoStart(int set) async {
      if (active && rest.auto && exercise != null) {
        await timer.start(
          widget.id,
          restSeconds,
          restNotice(l10n),
          setKey: '${exercise.plan.id}:$set',
        );
      }
    }

    Future<void> goTo(int next) async {
      if (next < 1 || next > exercises.length) return;
      if (session == null) {
        setState(() => preview = next);
      } else {
        await write((repo) => repo.position(widget.id, next));
      }
    }

    return InsetList(
      children: [
        Text(
          date.format(DateFormat.MMMMEEEEd(l10n.localeName)),
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: Space.xs),
        Row(
          children: [
            Expanded(
              child: Text(
                activityLabel(l10n, entry.day.activity),
                style: theme.textTheme.titleLarge,
              ),
            ),
            if (exercises.isNotEmpty)
              IconButton(
                tooltip: l10n.selectExercise,
                onPressed: () async {
                  final target = await showModalBottomSheet<int>(
                    context: context,
                    showDragHandle: true,
                    useSafeArea: true,
                    builder: (sheetContext) => InsetList(
                      children: [
                        for (final item in exercises)
                          ListTile(
                            title: Text(item.text.name),
                            selected: position == item.plan.position,
                            onTap: () =>
                                Navigator.of(sheetContext)
                                    .pop(item.plan.position),
                          ),
                      ],
                    ),
                  );
                  if (target != null && mounted) await goTo(target);
                },
                icon: const Icon(Icons.view_list_outlined),
              ),
          ],
        ),
        Text(
          [
            if (session != null) statusLabel(l10n, session.status),
            if (entry.week.deload) l10n.deload,
            if (exercises.isNotEmpty)
              l10n.exercisePosition(position, exercises.length),
          ].join(' · '),
          style: theme.textTheme.bodySmall,
        ),
        if (exercise != null) ...[
          const SizedBox(height: Space.xl),
          _PrescriptionPanel(exercise: exercise, units: units),
          if (session != null)
            for (var set = 1; set <= exercise.plan.sets; set++)
              _SetRow(
                number: set,
                log: logBySet[set],
                units: units,
                onEdit: !busy && (active || logBySet.containsKey(set))
                    ? () async {
                        final result = await editSet(
                          context,
                          exercise,
                          units,
                          logBySet[set],
                        );
                        if (result != null && mounted) {
                          await write((repo) async {
                            await repo.logSet(
                              exercise.plan,
                              set,
                              result.status,
                              data: result.data,
                            );
                            if (result.status == SetStatus.completed &&
                                logBySet[set]?.status != SetStatus.completed) {
                              await autoStart(set);
                            }
                          });
                        }
                      }
                    : null,
              ),
          const SizedBox(height: Space.md),
          if (active)
            RestTimerPanel(day: widget.id, defaultSeconds: restSeconds),
          if (active && nextSet != null)
            FilledButton(
              onPressed: busy
                  ? null
                  : () => write((repo) async {
                      await repo.logSet(
                        exercise.plan,
                        nextSet,
                        SetStatus.completed,
                      );
                      await HapticFeedback.selectionClick();
                      await autoStart(nextSet);
                    }),
              child: Text(l10n.completeSet),
            ),
          if (active && nextSet != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: busy
                    ? null
                    : () => write((repo) async {
                        await repo.skipExercise(exercise.plan);
                        if (position < exercises.length) {
                          await repo.position(widget.id, position + 1);
                        }
                      }),
                child: Text(l10n.skipExercise),
              ),
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                tooltip: l10n.previousExercise,
                onPressed: position == 1 || busy
                    ? null
                    : () => goTo(position - 1),
                icon: const Icon(Icons.chevron_left),
              ),
              IconButton(
                tooltip: l10n.nextExercise,
                onPressed: position == exercises.length || busy
                    ? null
                    : () => goTo(position + 1),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        ] else ...[
          const SizedBox(height: Space.lg),
          if (entry.duration case final duration?)
            Text(
              quantityLabel(l10n, duration),
              style: theme.textTheme.titleLarge,
            ),
          Text(activityDetails(l10n, entry.day.activity) ?? ''),
        ],
        if (session == null && exercise != null)
          FilledButton(
            onPressed: busy
                ? null
                : () => write((repo) async {
                    await repo.start(widget.id, date);
                    if (position != 1) await repo.position(widget.id, position);
                  }),
            child: Text(l10n.startWorkout),
          ),
        if (session == null && exercise == null && entry.day.activity != 'Rest')
          FilledButton(
            onPressed: busy
                ? null
                : () => write((repo) => repo.finish(widget.id, date)),
            child: Text(l10n.markCompleted),
          ),
        if (active)
          TextButton(
            onPressed: busy
                ? null
                : () async {
                    if (await confirmAction(
                          context,
                          l10n.finishConfirm,
                          action: l10n.finishWorkout,
                        ) &&
                        mounted) {
                      await write((repo) async {
                        await repo.finish(widget.id, date);
                        await timer.skip(day: widget.id);
                      });
                    }
                  },
            child: Text(l10n.finishWorkout),
          ),
        if (session == null && entry.day.activity != 'Rest')
          TextButton(
            onPressed: busy
                ? null
                : () =>
                      write((repo) => repo.finish(widget.id, date, skip: true)),
            child: Text(l10n.skipWorkout),
          ),
        if (ref.watch(activeWorkoutProvider).value case final other?
            when other.dayId != widget.id)
          TextButton(
            onPressed: () => openWorkout(context, other.dayId),
            child: Text(l10n.resumeWorkout),
          ),
        const _ProgramGuidance(),
      ],
    );
  }

  int? _nextSet(int sets, Map<int, SetLog> logs) {
    for (var index = 1; index <= sets; index++) {
      if (!logs.containsKey(index)) return index;
    }
    return null;
  }
}

class _PrescriptionPanel extends StatelessWidget {
  const _PrescriptionPanel({required this.exercise, required this.units});
  final ExercisePlan exercise;
  final UnitSystem units;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final prescription = Prescription.fromEncoded(exercise.plan.prescription);
    final target = targetLabel(l10n, prescription);
    final labels = [
      (
        l10n.sets,
        NumberFormat.decimalPattern(l10n.localeName).format(exercise.plan.sets),
      ),
      (
        prescription.targets.every((r) => r.unit == QuantityUnit.seconds)
            ? l10n.duration
            : l10n.reps,
        target,
      ),
      (l10n.rest, quantityLabel(l10n, prescription.rest)),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(exercise.text.name, style: theme.textTheme.headlineSmall),
        ExerciseDemo(
          key: ValueKey(exercise.exercise.id),
          exerciseId: exercise.exercise.id,
        ),
        const SizedBox(height: Space.lg),
        Wrap(
          spacing: Space.xl,
          runSpacing: Space.sm,
          children: [
            for (final (label, value) in labels)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: theme.textTheme.labelMedium),
                  Text(value, style: theme.textTheme.titleMedium),
                ],
              ),
          ],
        ),
        const SizedBox(height: Space.sm),
        TextButton(
          onPressed: () => showModalBottomSheet<void>(
            context: context,
            useSafeArea: true,
            showDragHandle: true,
            isScrollControlled: true,
            builder: (context) => FractionallySizedBox(
              heightFactor: 0.8,
              child: InsetList(
                children: [
                  Text(exercise.text.name, style: theme.textTheme.titleLarge),
                  const SizedBox(height: Space.lg),
                  Text(l10n.technique, style: theme.textTheme.labelLarge),
                  Text(exercise.text.technique),
                  const SizedBox(height: Space.lg),
                  Text(l10n.alternatives, style: theme.textTheme.labelLarge),
                  Text(exercise.text.alternative),
                  const SizedBox(height: Space.lg),
                  Text(l10n.load, style: theme.textTheme.labelLarge),
                  for (final option in prescription.loadOptions)
                    Text(_loadOption(l10n, option)),
                  if (prescription.rir case final rir?) ...[
                    const SizedBox(height: Space.lg),
                    Text(l10n.rir, style: theme.textTheme.labelLarge),
                    Text(quantityLabel(l10n, rir)),
                  ],
                  const SizedBox(height: Space.lg),
                  OutlinedReference(url: exercise.exercise.reference),
                ],
              ),
            ),
          ),
          child: Text(l10n.referenceDetails),
        ),
      ],
    );
  }

  String _loadOption(AppLocalizations l10n, LoadOption option) {
    final label = loadKindLabel(l10n, option.kind);
    final min = option.minKg;
    if (min == null) return label;
    final unit = MeasurementUnit.mass;
    final converted = displayNumber(unit.display(min, units), l10n.localeName);
    final max = option.maxKg;
    final bounds = min == max || max == null
        ? converted
        : '$converted–${displayNumber(unit.display(max, units), l10n.localeName)}';
    return '$label · $bounds ${unit.symbol(units)}';
  }
}

class OutlinedReference extends StatelessWidget {
  const OutlinedReference({required this.url, super.key});
  final String url;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return TextButton.icon(
      onPressed: () async {
        final link = Uri.tryParse(url);
        var opened = false;
        if (link != null && link.scheme == 'https' && link.host.isNotEmpty) {
          try {
            opened = await launchUrl(
              link,
              mode: LaunchMode.externalApplication,
            );
          } on PlatformException {
            opened = false;
          }
        }
        if (!opened && context.mounted) showMessage(context, l10n.couldNotOpen);
      },
      icon: const Icon(Icons.open_in_new, size: 18),
      label: Text(l10n.exerciseReference),
    );
  }
}

class _SetRow extends StatelessWidget {
  const _SetRow({
    required this.number,
    required this.log,
    required this.units,
    required this.onEdit,
  });
  final int number;
  final SetLog? log;
  final UnitSystem units;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final status = log?.status;
    final unit = MeasurementUnit.mass;
    final details = [
      if (log?.kg case final kg?)
        '${displayNumber(unit.display(kg, units), l10n.localeName)} ${unit.symbol(units)}',
      if (log?.loadKind == LoadKind.bodyweight.name) l10n.bodyweight,
      if (log?.reps case final reps?) '$reps ${l10n.reps}',
      if (log?.seconds case final seconds?) l10n.secondsValue('$seconds'),
    ];
    return ListTile(
      onTap: onEdit,
      title: Text(l10n.setNumber(number)),
      subtitle: details.isEmpty ? null : Text(details.join(' · ')),
      trailing: Icon(
        switch (status) {
          SetStatus.completed => Icons.check,
          SetStatus.skipped => Icons.remove,
          _ => Icons.circle_outlined,
        },
        semanticLabel: switch (status) {
          SetStatus.completed => l10n.completed,
          SetStatus.skipped => l10n.skipped,
          _ => l10n.upcoming,
        },
        color: status == SetStatus.completed
            ? Theme.of(context).extension<ToneColors>()!.positive
            : null,
      ),
    );
  }
}

class _ProgramGuidance extends ConsumerWidget {
  const _ProgramGuidance();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final program = ref.watch(programProvider).value;
    if (program == null) return const SizedBox.shrink();
    return Wrap(
      children: [
        TextButton(
          onPressed: () =>
              _show(context, program, 'progression', l10n.progression),
          child: Text(l10n.progression),
        ),
        TextButton(
          onPressed: () => _show(context, program, 'guidance', l10n.safety),
          child: Text(l10n.safety),
        ),
      ],
    );
  }

  Future<void> _show(
    BuildContext context,
    Program program,
    String key,
    String title,
  ) {
    final content = jsonDecode(program.metadata) as Map<String, Object?>;
    final translations = Localizations.localeOf(context).languageCode == 'es'
        ? content['es']! as Map<String, Object?>
        : const <String, Object?>{};
    final rows = (content[key]! as List<Object?>).cast<Map<String, Object?>>();
    return showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => FractionallySizedBox(
        heightFactor: 0.8,
        child: InsetList(
          children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            for (final row in rows)
              Builder(
                builder: (context) {
                  final localized =
                      translations[row['title']] as List<Object?>?;
                  return ListTile(
                    title: Text(
                      localized?.first as String? ?? row['title']! as String,
                    ),
                    subtitle: Text(
                      localized?.last as String? ?? row['text']! as String,
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}
