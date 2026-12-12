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
import '../../../design_system/components/tone_icon.dart';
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
      title: l10n.routine,
      showAppBar: false,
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
          final today = ref.watch(selectedDateProvider);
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
              final activity = entries[today.iso]
                  ?.where((entry) => entry.day.activity != 'Rest')
                  .firstOrNull;
              return activity == null
                  ? InsetList(
                      children: [
                        EmptyState(l10n.emptyRoutine),
                        TextButton(
                          onPressed: () => context.go('/exercises'),
                          child: Text(l10n.addExercise),
                        ),
                      ],
                    )
                  : _WorkoutDay(
                      key: ValueKey(activity.day.id),
                      id: activity.day.id,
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
    if (entry == null || entry.day.activity == 'Rest') {
      return InsetList(children: [EmptyState(l10n.emptyRoutine)]);
    }

    final session = entry.session;
    final date = session == null
        ? CalendarDate.parse(
            entry.day.sourceDate,
          ).add(entry.day.programId == ProgramRepository.id ? widget.offset : 0)
        : CalendarDate.parse(session.date);
    final tag = ref.watch(
      calendarTagsProvider.select((state) => state.value?[date.iso]),
    );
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
          style: theme.textTheme.labelMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: Space.sm),
        Row(
          children: [
            Expanded(
              child: Text(
                tag ?? activityLabel(l10n, entry.day.activity),
                style: theme.textTheme.headlineSmall,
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
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        if (exercise != null) ...[
          const SizedBox(height: Space.xl),
          _PrescriptionPanel(
            exercise: exercise,
            previous: position == 1 || busy ? null : () => goTo(position - 1),
            next: position == exercises.length || busy
                ? null
                : () => goTo(position + 1),
          ),
          if (session == null || active)
            RestTimerPanel(day: widget.id, defaultSeconds: restSeconds),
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
  const _PrescriptionPanel({required this.exercise, this.previous, this.next});
  final ExercisePlan exercise;
  final VoidCallback? previous, next;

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
        ExerciseDemo(
          key: ValueKey(exercise.exercise.id),
          exerciseId: exercise.exercise.id,
        ),
        const SizedBox(height: Space.md),
        Row(
          children: [
            IconButton(
              tooltip: l10n.previousExercise,
              onPressed: previous,
              icon: ToneIcon(
                'left-arrow',
                size: 18,
                color: previous == null ? theme.disabledColor : null,
              ),
            ),
            Expanded(
              child: Text(
                exercise.text.name,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge,
              ),
            ),
            IconButton(
              tooltip: l10n.nextExercise,
              onPressed: next,
              icon: ToneIcon(
                'right-arrow',
                size: 18,
                color: next == null ? theme.disabledColor : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.md),
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: Space.lg,
            vertical: Space.md,
          ),
          decoration: BoxDecoration(
            color: theme.extension<ToneColors>()!.secondaryBackground,
            borderRadius: BorderRadius.circular(Corners.large),
          ),
          child: Row(
            children: [
              for (final (index, item) in labels.indexed) ...[
                if (index > 0)
                  Container(
                    width: 1,
                    height: 32,
                    margin: const EdgeInsets.symmetric(horizontal: Space.md),
                    color: theme.extension<ToneColors>()!.grid,
                  ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.$1, style: theme.textTheme.labelMedium),
                      const SizedBox(height: Space.xs),
                      Text(item.$2, style: theme.textTheme.titleMedium),
                    ],
                  ),
                ),
              ],
            ],
          ),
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
                  if (exercise.text.technique.isNotEmpty) ...[
                    Text(l10n.technique, style: theme.textTheme.labelLarge),
                    Text(exercise.text.technique),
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
    final theme = Theme.of(context);
    final tone = theme.extension<ToneColors>()!;
    final status = log?.status;
    final unit = MeasurementUnit.mass;
    final details = [
      if (log?.kg case final kg?)
        '${displayNumber(unit.display(kg, units), l10n.localeName)} ${unit.symbol(units)}',
      if (log?.loadKind == LoadKind.bodyweight.name) l10n.bodyweight,
      if (log?.reps case final reps?) '$reps ${l10n.reps}',
      if (log?.seconds case final seconds?) l10n.secondsValue('$seconds'),
    ];
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: tone.grid.withValues(alpha: 0.75)),
        ),
      ),
      child: ListTile(
        onTap: onEdit,
        contentPadding: const EdgeInsets.symmetric(vertical: Space.xs),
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
          color: status == SetStatus.completed ? tone.positive : null,
        ),
      ),
    );
  }
}
