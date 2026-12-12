import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/database/tone_database.dart';
import '../../../core/localization/formatting.dart';
import '../../../design_system/components/feedback.dart';
import '../../../design_system/components/screen.dart';
import '../../../design_system/components/tone_icon.dart';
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

bool isRoutine(ScheduledActivity entry) => !const {
  'Mobility',
  'Recovery',
  'Walk',
  'Rest',
}.contains(entry.day.activity);

class ScheduleScreen extends ConsumerWidget {
  const ScheduleScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final selected = ref.watch(selectedDateProvider);
    final calendar = ref.watch(calendarProvider);
    final tags =
        ref.watch(calendarTagsProvider).value ?? const <String, String>{};
    final today = CalendarDate.fromLocal(DateTime.now());
    final month = CalendarDate(selected.year, selected.month, 1);
    final nextMonth = CalendarDate(selected.year, selected.month + 1, 1);
    final first = month.add(1 - month.weekday);
    final weekCount = (nextMonth.daysSince(first) + 6) ~/ 7;
    void select(CalendarDate date) =>
        ref.read(selectedDateProvider.notifier).select(date);
    return ToneScreen(
      title: l10n.calendar,
      settings: false,
      showAppBar: false,
      body: calendar.when(
        loading: () => const ToneLoading(),
        error: (_, _) => Center(child: EmptyState(l10n.couldNotLoad)),
        data: (program) {
          final range = ref.watch(
            scheduleRangeProvider((
              first: first,
              last: first.add(weekCount * 7 - 1),
              offset: program.offset,
            )),
          );
          final all = range.value ?? const <String, List<ScheduledActivity>>{};
          final selectedEntries = all[selected.iso] ?? const [];
          return InsetList(
            children: [
              ToneCard(
                padding: const EdgeInsets.fromLTRB(
                  Space.md,
                  Space.sm,
                  Space.md,
                  Space.xs,
                ),
                child: Column(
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
                          tooltip: l10n.previousMonth,
                          onPressed: () => select(
                            CalendarDate(month.year, month.month - 1, 1),
                          ),
                          icon: const ToneIcon('left-arrow', size: 18),
                        ),
                        IconButton(
                          tooltip: l10n.nextMonth,
                          onPressed: () => select(nextMonth),
                          icon: const ToneIcon('right-arrow', size: 18),
                        ),
                        IconButton(
                          tooltip: l10n.chooseDate,
                          onPressed: () async {
                            final picked = await selectCalendarDate(
                              context,
                              selected,
                              program,
                            );
                            if (picked != null && context.mounted) {
                              select(picked);
                            }
                          },
                          icon: const ToneIcon('calendar'),
                        ),
                      ],
                    ),
                    const SizedBox(height: Space.sm),
                    Row(
                      children: [
                        for (var index = 0; index < 7; index++)
                          Expanded(
                            child: Text(
                              first
                                  .add(index)
                                  .format(DateFormat.E(l10n.localeName)),
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                            ),
                          ),
                      ],
                    ),
                    for (var week = 0; week < weekCount; week++)
                      Row(
                        children: [
                          for (var index = 0; index < 7; index++)
                            Expanded(
                              child: Builder(
                                builder: (context) {
                                  final date = first.add(week * 7 + index);
                                  final activities =
                                      all[date.iso] ??
                                      const <ScheduledActivity>[];
                                  final tag =
                                      tags[date.iso] ??
                                      activities
                                          .where(isRoutine)
                                          .map(
                                            (e) => activityLabel(
                                              l10n,
                                              e.day.activity,
                                            ),
                                          )
                                          .firstOrNull;
                                  return _MonthCell(
                                    date: date,
                                    isToday: date == today,
                                    selected: date == selected,
                                    inMonth: date.month == month.month,
                                    tag: tag,
                                    onSelect: () => select(date),
                                    onEdit: () async {
                                      select(date);
                                      await _editTag(
                                        context,
                                        ref,
                                        date,
                                        tags[date.iso],
                                      );
                                    },
                                  );
                                },
                              ),
                            ),
                        ],
                      ),
                    Wrap(
                      alignment: WrapAlignment.center,
                      children: [
                        TextButton(
                          onPressed: () => select(today),
                          child: Text(l10n.today),
                        ),
                        TextButton(
                          onPressed: () => select(today.add(1)),
                          child: Text(l10n.tomorrow),
                        ),
                        TextButton(
                          onPressed: () async {
                            final date =
                                await showModalBottomSheet<CalendarDate>(
                                  context: context,
                                  useSafeArea: true,
                                  builder: (_) => _Upcoming(
                                    first: today,
                                    offset: program.offset,
                                  ),
                                );
                            if (context.mounted && date != null) {
                              select(date);
                            }
                          },
                          child: Text(l10n.next52),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              ToneCard(
                margin: const EdgeInsets.only(top: Space.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            selected.format(
                              DateFormat.MMMMEEEEd(l10n.localeName),
                            ),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        IconButton(
                          tooltip: l10n.editDateTag,
                          onPressed: () => _editTag(
                            context,
                            ref,
                            selected,
                            tags[selected.iso],
                          ),
                          icon: const Icon(Icons.label_outline),
                        ),
                      ],
                    ),
                    if (tags[selected.iso] case final label?)
                      Text(
                        label,
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                    if (range.hasError) EmptyState(l10n.couldNotLoad),
                    for (final entry in selectedEntries)
                      if (entry.day.activity != 'Rest')
                        _DaySummary(entry: entry, tag: tags[selected.iso]),
                    if (!program.imported && selectedEntries.isEmpty)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: () => context.push('/settings'),
                          child: Text(l10n.importDefaultPlan),
                        ),
                      ),
                    if (program.imported &&
                        selected.compareTo(program.start) < 0)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: () => select(program.start),
                          child: Text(l10n.jumpToStart),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

Future<void> _editTag(
  BuildContext context,
  WidgetRef ref,
  CalendarDate date,
  String? label,
) async {
  final l10n = AppLocalizations.of(context);
  var text = label ?? '';
  final selected = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.editDateTag),
      content: TextFormField(
        initialValue: text,
        autofocus: true,
        maxLength: 40,
        decoration: InputDecoration(hintText: l10n.dateTagHint),
        onChanged: (value) => text = value,
      ),
      actions: [
        if (label != null)
          TextButton(
            onPressed: () => Navigator.pop(context, ''),
            child: Text(l10n.removeTag),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, text),
          child: Text(l10n.save),
        ),
      ],
    ),
  );
  if (selected != null && context.mounted) {
    await saveAction(
      context,
      () => ref.read(programRepositoryProvider).setTag(date, selected),
    );
  }
}

Future<CalendarDate?> selectCalendarDate(
  BuildContext context,
  CalendarDate selected,
  ProgramCalendar calendar,
) async {
  final date = await showDatePicker(
    context: context,
    initialDate: selected.local,
    firstDate: DateTime(1900),
    lastDate: DateTime(2200, 12, 31),
  );
  return date == null ? null : CalendarDate.fromLocal(date);
}

class _MonthCell extends StatelessWidget {
  const _MonthCell({
    required this.date,
    required this.isToday,
    required this.selected,
    required this.inMonth,
    required this.tag,
    required this.onSelect,
    required this.onEdit,
  });
  final CalendarDate date;
  final bool isToday, selected, inMonth;
  final String? tag;
  final VoidCallback onSelect, onEdit;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<ToneColors>()!;
    final label = [
      date.format(DateFormat.yMMMMEEEEd(l10n.localeName)),
      if (isToday) l10n.today,
      ?tag,
    ].join(', ');
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      onTap: onSelect,
      onLongPress: onEdit,
      excludeSemantics: true,
      child: Tooltip(
        message: tag ?? l10n.editDateTag,
        triggerMode: TooltipTriggerMode.manual,
        child: InkWell(
          borderRadius: BorderRadius.circular(Corners.small),
          onTap: onSelect,
          onLongPress: onEdit,
          child: Ink(
            decoration: BoxDecoration(
              color: selected ? colors.raised : Colors.transparent,
              borderRadius: BorderRadius.circular(Corners.small),
              border: isToday
                  ? Border.all(
                      color: selected
                          ? colors.calendarAccent
                          : colors.muted.withValues(alpha: 0.7),
                    )
                  : null,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '${date.day}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: isToday ? FontWeight.w700 : null,
                      color: inMonth ? null : colors.muted,
                      decoration: null,
                    ),
                  ),
                  if (tag != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Text(
                        tag!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 9,
                          color: colors.calendarAccent,
                        ),
                      ),
                    )
                  else
                    const SizedBox(height: 11),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DaySummary extends ConsumerWidget {
  const _DaySummary({required this.entry, this.tag});
  final ScheduledActivity entry;
  final String? tag;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final details = activityDetails(l10n, entry.day.activity);
    final rows = isRoutine(entry)
        ? ref
              .watch(
                exercisePlansProvider((
                  day: entry.day.id,
                  locale: Localizations.localeOf(context).languageCode,
                )),
              )
              .value
        : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tag ?? activityLabel(l10n, entry.day.activity),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              if (entry.session case final session?)
                Text(
                  statusLabel(l10n, session.status),
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: session.status == SessionStatus.completed
                        ? Theme.of(context).extension<ToneColors>()!.positive
                        : Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
          if (entry.duration case final duration?)
            Padding(
              padding: const EdgeInsets.only(top: Space.xs),
              child: Text(
                quantityLabel(l10n, duration),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          if (details != null)
            Padding(
              padding: const EdgeInsets.only(top: Space.xs),
              child: Text(details),
            ),
          if (rows != null)
            Padding(
              padding: const EdgeInsets.only(top: Space.sm),
              child: Column(
                children: [
                  for (final row in rows.take(4))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(row.text.name),
                      subtitle: Text(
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
              ),
            ),
          if (isRoutine(entry))
            Padding(
              padding: const EdgeInsets.only(top: Space.sm),
              child: FilledButton(
                onPressed: () => openWorkout(context, entry.day.id),
                child: Text(l10n.openWorkout),
              ),
            ),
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
    final tags =
        ref.watch(calendarTagsProvider).value ?? const <String, String>{};
    return range.when(
      loading: () => const ToneLoading(),
      error: (_, _) => EmptyState(l10n.couldNotLoad),
      data: (days) => ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: Space.lg),
        itemCount: 53,
        itemBuilder: (context, index) {
          final date = first.add(index);
          final names =
              days[date.iso]
                  ?.where((e) => e.day.activity != 'Rest')
                  .map((e) => activityLabel(l10n, e.day.activity))
                  .toList() ??
              [];
          final tag =
              tags[date.iso] ?? (names.isEmpty ? null : names.join(' · '));
          return ListTile(
            title: Text(date.format(DateFormat.MMMMEEEEd(l10n.localeName))),
            subtitle: tag == null ? null : Text(tag),
            onTap: () => Navigator.pop(context, date),
          );
        },
      ),
    );
  }
}
