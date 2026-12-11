import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../bootstrap/providers.dart';
import '../../../core/database/tone_database.dart';
import '../../../core/localization/formatting.dart';
import '../../../design_system/components/screen.dart';
import '../../../design_system/theme/tone_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../exercises/domain/prescription.dart';
import '../data/program_repository.dart';
import '../domain/calendar_date.dart';

String statusLabel(AppLocalizations l10n, SessionStatus? status) =>
    switch (status) {
      null => l10n.upcoming,
      SessionStatus.active => l10n.active,
      SessionStatus.completed => l10n.completed,
      SessionStatus.partial => l10n.partial,
      SessionStatus.skipped => l10n.skipped,
    };

void openWorkout(BuildContext context, String day) =>
    context.go(Uri(path: '/workout', queryParameters: {'day': day}).toString());

class ScheduleScreen extends ConsumerStatefulWidget {
  const ScheduleScreen({super.key});

  @override
  ConsumerState<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends ConsumerState<ScheduleScreen> {
  CalendarDate? selection;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final today = CalendarDate.fromLocal(DateTime.now());
    final selected = selection ?? today;
    final calendar = ref.watch(calendarProvider);
    return ToneScreen(
      title: l10n.schedule,
      body: calendar.when(
        loading: () => const ToneLoading(),
        error: (error, stack) => Center(
          child: TextButton(
            onPressed: () => ref.invalidate(programReadyProvider),
            child: Text(l10n.retry),
          ),
        ),
        data: (dates) {
          final first = selected.add(1 - selected.weekday);
          final week = ref.watch(
            scheduleRangeProvider((
              first: first,
              last: first.add(6),
              offset: dates.offset,
            )),
          );
          final weekData = week.value;
          return InsetList(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      selected.format(DateFormat.yMMMM(l10n.localeName)),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.previousWeek,
                    onPressed: () =>
                        setState(() => selection = selected.add(-7)),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  IconButton(
                    tooltip: l10n.nextWeek,
                    onPressed: () =>
                        setState(() => selection = selected.add(7)),
                    icon: const Icon(Icons.chevron_right),
                  ),
                  IconButton(
                    tooltip: l10n.chooseDate,
                    onPressed: () async {
                      final date = await selectCalendarDate(
                        context,
                        selected,
                        dates,
                      );
                      if (date != null && mounted)
                        setState(() => selection = date);
                    },
                    icon: const Icon(Icons.calendar_month_outlined),
                  ),
                ],
              ),
              _DateStrip(
                first: first,
                selected: selected,
                scheduled: weekData ?? const {},
                onSelect: (day) => setState(() => selection = day),
              ),
              Wrap(
                spacing: Space.xs,
                children: [
                  TextButton(
                    onPressed: () => setState(() => selection = today),
                    child: Text(l10n.today),
                  ),
                  TextButton(
                    onPressed: () => setState(() => selection = today.add(1)),
                    child: Text(l10n.tomorrow),
                  ),
                  TextButton(
                    onPressed: () async {
                      final date = await showModalBottomSheet<CalendarDate>(
                        context: context,
                        showDragHandle: true,
                        isScrollControlled: true,
                        useSafeArea: true,
                        builder: (_) =>
                            _Upcoming(first: today, offset: dates.offset),
                      );
                      if (mounted && date != null)
                        setState(() => selection = date);
                    },
                    child: Text(l10n.next52),
                  ),
                ],
              ),
              const SizedBox(height: Space.lg),
              Text(
                selected.format(DateFormat.MMMMEEEEd(l10n.localeName)),
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: Space.sm),
              if (week.hasError)
                EmptyState(l10n.couldNotLoad)
              else if (weekData == null)
                const ToneLoading()
              else if (weekData[selected.iso] case final entries?) ...[
                for (final entry in entries) _DaySummary(entry: entry),
              ] else ...[
                EmptyState(l10n.noPlan),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => setState(() => selection = dates.start),
                    child: Text(l10n.jumpToStart),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

Future<CalendarDate?> selectCalendarDate(
  BuildContext context,
  CalendarDate selected,
  ProgramCalendar calendar,
) async {
  final first = DateTime(selected.year - 30);
  final last = DateTime(selected.year + 30, 12, 31);
  final date = await showDatePicker(
    context: context,
    firstDate: calendar.start.local.isBefore(first)
        ? calendar.start.local
        : first,
    lastDate: calendar.end.local.isAfter(last) ? calendar.end.local : last,
    initialDate: selected.local,
  );
  return date == null ? null : CalendarDate.fromLocal(date);
}

class _DateStrip extends StatelessWidget {
  const _DateStrip({
    required this.first,
    required this.selected,
    required this.scheduled,
    required this.onSelect,
  });

  final CalendarDate first, selected;
  final Map<String, List<ScheduledActivity>> scheduled;
  final ValueChanged<CalendarDate> onSelect;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final minWidth = MediaQuery.textScalerOf(context).scale(16) * 3;
        final width = constraints.maxWidth / 7 >= minWidth
            ? constraints.maxWidth / 7
            : minWidth;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var offset = 0; offset < 7; offset++)
                Builder(
                  builder: (context) {
                    final day = first.add(offset);
                    final done =
                        scheduled[day.iso]?.any(
                          (e) => e.session?.status == SessionStatus.completed,
                        ) ??
                        false;
                    final isSelected = day == selected;
                    final statuses = scheduled[day.iso]
                        ?.map((e) => statusLabel(l10n, e.session?.status))
                        .join(', ');
                    return SizedBox(
                      width: width,
                      child: Semantics(
                        selected: isSelected,
                        button: true,
                        label: [
                          day.format(DateFormat.yMMMMEEEEd(l10n.localeName)),
                          ?statuses,
                        ].join(', '),
                        onTap: () => onSelect(day),
                        excludeSemantics: true,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(Corners.medium),
                          onTap: () => onSelect(day),
                          child: Ink(
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? theme.extension<ToneColors>()!.raised
                                  : null,
                              borderRadius: BorderRadius.circular(
                                Corners.medium,
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: Space.sm,
                              ),
                              child: Column(
                                children: [
                                  Text(
                                    day.format(DateFormat.E(l10n.localeName)),
                                    style: theme.textTheme.labelSmall,
                                  ),
                                  const SizedBox(height: Space.xs),
                                  Text(
                                    day.format(DateFormat.d(l10n.localeName)),
                                  ),
                                  if (done)
                                    Icon(
                                      Icons.check,
                                      size: 12,
                                      color: theme
                                          .extension<ToneColors>()!
                                          .positive,
                                    )
                                  else
                                    const SizedBox(height: 12),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        );
      },
    );
  }
}

class _DaySummary extends ConsumerWidget {
  const _DaySummary({required this.entry});
  final ScheduledActivity entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final details = activityDetails(l10n, entry.day.activity);
    final exercises = details == null
        ? ref.watch(
            exercisePlansProvider((
              day: entry.day.id,
              locale: Localizations.localeOf(context).languageCode,
            )),
          )
        : null;
    final rows = exercises?.value;
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.xl, top: Space.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            activityLabel(l10n, entry.day.activity),
            style: theme.textTheme.headlineSmall,
          ),
          const SizedBox(height: Space.sm),
          Text(
            [
              l10n.week(entry.day.week),
              phaseLabel(l10n, entry.week.phase),
              if (entry.week.deload) l10n.deload,
              if (entry.session != null || details == null)
                statusLabel(l10n, entry.session?.status),
            ].join(' · '),
            style: theme.textTheme.bodySmall,
          ),
          if (details != null) ...[
            const SizedBox(height: Space.lg),
            if (entry.duration case final duration?)
              Text(
                quantityLabel(l10n, duration),
                style: theme.textTheme.titleLarge,
              ),
            Text(details),
          ],
          if (rows != null) ...[
            const SizedBox(height: Space.lg),
            Text(
              l10n.exerciseCount(rows.length),
              style: theme.textTheme.labelMedium,
            ),
            for (final row in rows.take(3))
              ListTile(
                title: Text(row.text.name),
                trailing: Text(
                  l10n.setTarget(
                    row.plan.sets,
                    targetLabel(
                      l10n,
                      Prescription.fromEncoded(row.plan.prescription),
                    ),
                  ),
                ),
              ),
          ],
          if (exercises?.hasError ?? false) EmptyState(l10n.couldNotLoad),
          if (entry.day.activity != 'Rest') ...[
            const SizedBox(height: Space.lg),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => openWorkout(context, entry.day.id),
                child: Text(l10n.openWorkout),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Upcoming extends ConsumerWidget {
  const _Upcoming({required this.first, required this.offset});
  final CalendarDate first;
  final int offset;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final range = ref.watch(
      scheduleRangeProvider((
        first: first,
        last: first.add(52),
        offset: offset,
      )),
    );
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.68,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.next52, style: Theme.of(context).textTheme.titleLarge),
            Expanded(
              child: range.when(
                loading: () => const ToneLoading(),
                error: (error, stack) => EmptyState(l10n.couldNotLoad),
                data: (days) => ListView.builder(
                  itemCount: 53,
                  itemBuilder: (context, index) {
                    final date = first.add(index);
                    final entries = days[date.iso];
                    final activity = entries
                        ?.map((e) => activityLabel(l10n, e.day.activity))
                        .join(' · ');
                    return ListTile(
                      title: Text(
                        date.format(DateFormat.MMMMEEEEd(l10n.localeName)),
                      ),
                      subtitle: Text(activity ?? l10n.noPlan),
                      onTap: () => Navigator.pop(context, date),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
