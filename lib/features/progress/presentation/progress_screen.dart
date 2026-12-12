import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../bootstrap/providers.dart';
import '../../../core/database/tone_database.dart';
import '../../../core/localization/formatting.dart';
import '../../../design_system/components/screen.dart';
import '../../../design_system/theme/tone_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../exercises/domain/prescription.dart';
import '../../schedule/data/program_repository.dart';
import '../../schedule/domain/calendar_date.dart';
import '../../schedule/presentation/schedule_screen.dart';
import '../../settings/data/preferences.dart';
import '../data/progress_repository.dart';
import 'measurement_editor.dart';

enum _Range {
  month(1),
  three(3),
  six(6),
  all(0);

  const _Range(this.months);
  final int months;

  bool includes(CalendarDate date, CalendarDate today) {
    if (this == all) return true;
    final monthStart = CalendarDate(today.year, today.month - months, 1);
    final monthEnd = CalendarDate(monthStart.year, monthStart.month + 1, 0);
    final first = CalendarDate(
      monthStart.year,
      monthStart.month,
      math.min(today.day, monthEnd.day),
    );
    return date.compareTo(first) >= 0;
  }
}

class ProgressScreen extends ConsumerStatefulWidget {
  const ProgressScreen({super.key});

  @override
  ConsumerState<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends ConsumerState<ProgressScreen> {
  bool training = false;
  Metric metric = Metric.weight;
  _Range range = _Range.three;
  String? exercise;
  String? inspected;
  CalendarDate? week;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final units = ref.watch(
      preferencesProvider.select(
        (state) => state.value?.units ?? UnitSystem.metric,
      ),
    );
    return ToneScreen(
      title: l10n.progress,
      actions: [
        if (!training)
          IconButton(
            tooltip: l10n.addMeasurement,
            icon: const Icon(Icons.add),
            onPressed: () => openMeasurementEditor(context, units, metric),
          ),
      ],
      body: Padding(
        padding: const EdgeInsets.fromLTRB(Space.lg, Space.xs, Space.lg, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Choices<bool>(
              selection: training,
              choices: {false: l10n.measurements, true: l10n.trainingHistory},
              choose: (value) => setState(() => training = value),
            ),
            if (!training)
              _Choices(
                selection: metric,
                choices: {
                  for (final value in Metric.values)
                    value: metricLabel(l10n, value),
                },
                choose: (selected) => setState(() {
                  metric = selected;
                  inspected = null;
                }),
              )
            else
              _ExerciseChoice(
                value: exercise,
                onChanged: (value) => setState(() {
                  exercise = value;
                  week = null;
                }),
              ),
            _Choices(
              selection: range,
              choices: {
                _Range.month: l10n.month,
                _Range.three: l10n.threeMonths,
                _Range.six: l10n.sixMonths,
                _Range.all: l10n.allTime,
              },
              choose: (value) => setState(() {
                range = value;
                inspected = null;
                week = null;
              }),
            ),
            const SizedBox(height: Space.sm),
            Expanded(
              child: training
                  ? _Training(
                      exercise: exercise,
                      range: range,
                      units: units,
                      week: week,
                      onSelect: (date) => setState(() => week = date),
                    )
                  : _Measurements(
                      metric: metric,
                      range: range,
                      units: units,
                      selected: inspected,
                      onSelect: (id) => setState(() => inspected = id),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Choices<T> extends StatelessWidget {
  const _Choices({
    required this.selection,
    required this.choices,
    required this.choose,
  });
  final T selection;
  final Map<T, String> choices;
  final ValueChanged<T> choose;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Container(
      margin: const EdgeInsets.only(bottom: Space.sm),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Theme.of(context).extension<ToneColors>()!.secondaryBackground,
        borderRadius: BorderRadius.circular(Corners.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final entry in choices.entries)
            Semantics(
              selected: entry.key == selection,
              child: TextButton(
                style: TextButton.styleFrom(
                  backgroundColor: entry.key == selection
                      ? Theme.of(context).colorScheme.primary
                      : Colors.transparent,
                  foregroundColor: entry.key == selection
                      ? Theme.of(context).colorScheme.onPrimary
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                  padding: const EdgeInsets.symmetric(
                    horizontal: Space.md,
                    vertical: Space.sm,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(Corners.pill),
                  ),
                ),
                onPressed: () => choose(entry.key),
                child: Text(entry.value),
              ),
            ),
        ],
      ),
    ),
  );
}

typedef _Point = ({MeasurementEntry entry, CalendarDate date, double value});

class _Measurements extends ConsumerWidget {
  const _Measurements({
    required this.metric,
    required this.range,
    required this.units,
    required this.selected,
    required this.onSelect,
  });
  final Metric metric;
  final _Range range;
  final UnitSystem units;
  final String? selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final history = ref.watch(measurementsProvider);
    return history.when(
      loading: () => const ToneLoading(),
      error: (_, _) => EmptyState(l10n.couldNotLoad),
      data: (rows) {
        final points = _points(
          kDebugMode && rows.isEmpty ? _previewMeasurements() : rows,
        );
        if (points.isEmpty) {
          return ListView(children: [EmptyState(l10n.noMeasurements)]);
        }
        final current =
            points.where((p) => p.entry.record.id == selected).firstOrNull ??
            points.last;
        final unit = metric.unit?.symbol(units) ?? '';
        final dateFormat = DateFormat.yMMMd(l10n.localeName);
        String valueText(double value) =>
            '${displayNumber(value, l10n.localeName)} $unit'.trim();
        return ListView.builder(
          itemCount: points.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              return Column(
                children: [
                  const SizedBox(height: Space.sm),
                  Text(
                    valueText(current.value),
                    style: Theme.of(context).textTheme.displaySmall,
                  ),
                  Text(current.date.format(dateFormat)),
                  const SizedBox(height: Space.lg),
                  if (points.map((p) => p.date).toSet().length > 1)
                    _LinePanel(points: points, onSelect: onSelect),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      l10n.history,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ],
              );
            }
            final point = points[points.length - index];
            return ListTile(
              title: Text(point.date.format(dateFormat)),
              subtitle: point.entry.record.notes == null
                  ? null
                  : Text(point.entry.record.notes!),
              trailing: Text(valueText(point.value)),
              onTap: () => openMeasurementEditor(
                context,
                units,
                metric,
                entry: point.entry,
              ),
            );
          },
        );
      },
    );
  }

  List<_Point> _points(List<MeasurementEntry> rows) {
    final result = <_Point>[];
    final today = CalendarDate.fromLocal(DateTime.now());
    final heights = {
      for (final entry in rows) entry.record.date: ?entry.values[Metric.height],
    };
    double? height;
    for (final entry in rows) {
      final date = CalendarDate.parse(entry.record.date);
      height = heights[entry.record.date] ?? height;
      var value = entry.values[metric];
      if (entry.values[Metric.weight] case final kg?
          when metric == Metric.bmi && height != null) {
        value = kg / math.pow(height / 100, 2);
      }
      if (value != null && range.includes(date, today)) {
        result.add((
          entry: entry,
          date: date,
          value: metric.unit?.display(value, units) ?? value,
        ));
      }
    }
    return result;
  }
}

class _LinePanel extends StatelessWidget {
  const _LinePanel({required this.points, required this.onSelect});
  final List<_Point> points;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<ToneColors>()!;
    final dates = DateFormat.MMMd(AppLocalizations.of(context).localeName);
    final first = points.first.date;
    final last = points.last.date;
    // Multiple readings on a day stay in History; plot the day's latest reading.
    final daily = {for (final point in points) point.date: point}.values
        .toList();
    final values = daily.map((p) => p.value);
    final low = values.reduce(math.min), high = values.reduce(math.max);
    final padding = math.max((high - low) * 0.12, 0.1);
    return Column(
      children: [
        SizedBox(
          height: 155,
          child: LineChart(
            LineChartData(
              minX: 0,
              maxX: last.daysSince(first).toDouble(),
              minY: low - padding,
              maxY: high + padding,
              titlesData: const FlTitlesData(show: false),
              gridData: FlGridData(
                drawVerticalLine: false,
                getDrawingHorizontalLine: (_) => FlLine(color: colors.grid),
              ),
              borderData: FlBorderData(show: false),
              lineTouchData: LineTouchData(
                handleBuiltInTouches: false,
                touchCallback: (event, response) {
                  final hit = response?.lineBarSpots?.firstOrNull;
                  if (event.isInterestedForInteractions && hit != null) {
                    onSelect(daily[hit.spotIndex].entry.record.id);
                  }
                },
              ),
              lineBarsData: [
                LineChartBarData(
                  color: colors.chart,
                  barWidth: 1.5,
                  spots: [
                    for (final point in daily)
                      FlSpot(
                        point.date.daysSince(first).toDouble(),
                        point.value,
                      ),
                  ],
                ),
              ],
            ),
            duration: Duration.zero,
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(first.format(dates), style: theme.textTheme.bodySmall),
            Text(last.format(dates), style: theme.textTheme.bodySmall),
          ],
        ),
        const SizedBox(height: Space.xl),
      ],
    );
  }
}

class _ExerciseChoice extends ConsumerWidget {
  const _ExerciseChoice({required this.value, required this.onChanged});
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final catalog =
        ref
            .watch(
              _catalogProvider(Localizations.localeOf(context).languageCode),
            )
            .value ??
        [];
    return DropdownButton<String?>(
      value: catalog.any((item) => item.exerciseId == value) ? value : null,
      isExpanded: true,
      items: [
        DropdownMenuItem(value: null, child: Text(l10n.allExercises)),
        for (final item in catalog)
          DropdownMenuItem(value: item.exerciseId, child: Text(item.name)),
      ],
      onChanged: onChanged,
    );
  }
}

final _catalogProvider = StreamProvider.autoDispose
    .family<List<ExerciseTranslation>, String>(
      (ref, locale) => ref.watch(programRepositoryProvider).catalog(locale),
    );

class _Training extends ConsumerWidget {
  const _Training({
    required this.exercise,
    required this.range,
    required this.units,
    required this.week,
    required this.onSelect,
  });
  final String? exercise;
  final _Range range;
  final UnitSystem units;
  final CalendarDate? week;
  final ValueChanged<CalendarDate> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final history = ref.watch(trainingHistoryProvider(exercise));
    final offset = ref.watch(calendarProvider).value?.offset ?? 0;
    final planned = ref
        .watch(weeklyPlannedProvider((exercise: exercise, offset: offset)))
        .value;
    return history.when(
      loading: () => const ToneLoading(),
      error: (_, _) => EmptyState(l10n.couldNotLoad),
      data: (data) {
        final today = CalendarDate.fromLocal(DateTime.now());
        final entries =
            (kDebugMode && data.isEmpty ? _previewTrainingHistory() : data)
                .where(
                  (d) =>
                      range.includes(CalendarDate.parse(d.session.date), today),
                )
                .toList();
        if (entries.isEmpty) {
          return ListView(children: [EmptyState(l10n.noWorkouts)]);
        }
        final dates = DateFormat.yMMMd(l10n.localeName);
        final weeks = <CalendarDate, ({int planned, int done})>{};
        for (final entry in entries.reversed) {
          final date = CalendarDate.parse(entry.session.date);
          final monday = date.add(1 - date.weekday);
          final current = weeks[monday];
          weeks[monday] = (
            planned:
                planned?[monday.iso] ??
                ((current?.planned ?? 0) + entry.planned),
            done: (current?.done ?? 0) + entry.done,
          );
        }
        final chartWeeks = weeks.keys.toList();
        final selected = weeks.containsKey(week) ? week! : chartWeeks.last;
        final totals = weeks[selected]!;
        final colors = Theme.of(context).extension<ToneColors>()!;
        final sets = exercise == null
            ? null
            : ref.watch(exerciseHistoryProvider(exercise!)).value;
        final logs = sets
            ?.where(
              (row) =>
                  range.includes(CalendarDate.parse(row.session.date), today),
            )
            .toList();
        final comparison = logs == null ? null : comparableReps(logs);
        final completed = entries
            .where(
              (entry) =>
                  entry.planned > 0 &&
                  entry.session.status == SessionStatus.completed,
            )
            .length;
        return ListView.builder(
          itemCount: (logs?.length ?? entries.length) + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.weeklySets,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    l10n.completedSets(totals.done, totals.planned),
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  Text(selected.format(dates)),
                  if (exercise == null) Text(l10n.completedWorkouts(completed)),
                  if (comparison != null)
                    Text(
                      l10n.comparableReps(
                        comparison.previous,
                        comparison.current,
                      ),
                    ),
                  if (weeks.values.any((v) => v.planned != 0))
                    SizedBox(
                      height: 140,
                      child: BarChart(
                        BarChartData(
                          titlesData: const FlTitlesData(show: false),
                          gridData: FlGridData(
                            drawVerticalLine: false,
                            getDrawingHorizontalLine: (_) =>
                                FlLine(color: colors.grid),
                          ),
                          borderData: FlBorderData(show: false),
                          barTouchData: BarTouchData(
                            handleBuiltInTouches: false,
                            allowTouchBarBackDraw: true,
                            touchCallback: (event, response) {
                              final spot = response?.spot;
                              if (event.isInterestedForInteractions &&
                                  spot != null) {
                                onSelect(chartWeeks[spot.touchedBarGroupIndex]);
                              }
                            },
                          ),
                          barGroups: [
                            for (final (index, date) in chartWeeks.indexed)
                              BarChartGroupData(
                                x: index,
                                barRods: [
                                  BarChartRodData(
                                    toY: weeks[date]!.done.toDouble(),
                                    width: chartWeeks.length > 24 ? 4 : 8,
                                    color: colors.chart,
                                    backDrawRodData: BackgroundBarChartRodData(
                                      show: true,
                                      toY: weeks[date]!.planned.toDouble(),
                                      color: colors.grid,
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                        duration: Duration.zero,
                      ),
                    ),
                  const SizedBox(height: Space.lg),
                  Text(
                    l10n.history,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ],
              );
            }
            if (logs != null) {
              return _HistoricalSetRow(logs[index - 1], dates, units);
            }
            final entry = entries[index - 1];
            return ListTile(
              title: Text(activityLabel(l10n, entry.day.activity)),
              subtitle: Text(
                '${CalendarDate.parse(entry.session.date).format(dates)} · ${statusLabel(l10n, entry.session.status)}',
              ),
              trailing: Text(l10n.completedSets(entry.done, entry.planned)),
              onTap: entry.day.programId == 'preview'
                  ? null
                  : () => openWorkout(context, entry.day.id),
            );
          },
        );
      },
    );
  }
}

/// Keeps the Progress screen useful in debug builds before a local workout
/// history exists. This never writes to the database and is absent from
/// release builds.
List<MeasurementEntry> _previewMeasurements() {
  final today = CalendarDate.fromLocal(DateTime.now());
  final now = DateTime.now().toUtc();
  return [
    for (var index = 0; index < 52; index++)
      (
        record: MeasurementRecord(
          id: 'preview-measurement-$index',
          date: today.add(-7 * (51 - index)).iso,
          notes: index % 9 == 0 ? 'Training block check-in' : null,
          updatedAt: now,
          deleted: false,
        ),
        values: {
          Metric.weight: 84 - (index * 0.07) + math.sin(index / 3) * 0.35,
          Metric.height: 178,
          Metric.waist: 91 - (index * 0.08) + math.sin(index / 4) * 0.25,
        },
      ),
  ];
}

List<TrainingDay> _previewTrainingHistory() {
  final today = CalendarDate.fromLocal(DateTime.now());
  final now = DateTime.now().toUtc();
  return [
    for (var index = 0; index < 52; index++)
      _previewTrainingDay(index, today, now),
  ];
}

TrainingDay _previewTrainingDay(int index, CalendarDate today, DateTime now) {
  final planned = 10 + index % 4;
  final done = index % 5 == 0 ? planned - 3 : planned;
  final date = today.add(-index * 7);
  final dayId = 'preview-day-$index';
  final status = done == planned
      ? SessionStatus.completed
      : SessionStatus.partial;
  return (
    session: WorkoutSession(
      dayId: dayId,
      date: date.iso,
      status: status,
      position: 1,
      updatedAt: now,
    ),
    day: ScheduledDay(
      id: dayId,
      programId: 'preview',
      sourceDate: date.iso,
      week: 52 - index,
      activity: switch (index % 4) {
        0 => 'F-A',
        1 => 'U-A',
        2 => 'L-A',
        _ => 'F-B',
      },
    ),
    planned: planned,
    done: done,
  );
}

class _HistoricalSetRow extends StatelessWidget {
  const _HistoricalSetRow(this.entry, this.dates, this.units);
  final HistoricalSet entry;
  final DateFormat dates;
  final UnitSystem units;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final log = entry.log;
    final kind = log.loadKind == null
        ? null
        : LoadKind.values.byName(log.loadKind!);
    final unit = MeasurementUnit.mass;
    final volume = setVolume(entry);
    final values = [
      if (log.reps case final reps?) '$reps ${l10n.reps}',
      if (log.seconds case final seconds?) l10n.secondsValue('$seconds'),
      if (log.kg case final load?)
        '${displayNumber(unit.display(load, units), l10n.localeName)} ${unit.symbol(units)}',
      if (kind != null) loadKindLabel(l10n, kind),
      if (volume != null)
        l10n.setVolume(
          displayNumber(unit.display(volume, units), l10n.localeName),
          unit.symbol(units),
        ),
    ];
    return ListTile(
      title: Text(
        '${CalendarDate.parse(entry.session.date).format(dates)} · ${l10n.setNumber(log.number)}',
      ),
      subtitle: Text(
        values.isEmpty
            ? (log.status == SetStatus.completed
                  ? l10n.completed
                  : l10n.skipped)
            : values.join(' · '),
      ),
      onTap: () => openWorkout(context, entry.session.dayId),
    );
  }
}
