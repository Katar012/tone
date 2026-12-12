import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../design_system/components/feedback.dart';
import '../../../design_system/components/screen.dart';
import '../../../design_system/components/tone_icon.dart';
import '../../../design_system/theme/tone_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../schedule/data/program_repository.dart';
import '../../schedule/domain/calendar_date.dart';
import '../data/exercise_media_catalog.dart';
import '../data/wger_catalog.dart';
import 'exercise_demo.dart';

class ExerciseLibrary extends ConsumerStatefulWidget {
  const ExerciseLibrary({super.key});

  @override
  ConsumerState<ExerciseLibrary> createState() => _ExerciseLibraryState();
}

class _ExerciseLibraryState extends ConsumerState<ExerciseLibrary> {
  String query = '';
  int? category;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).languageCode;
    final catalog = ref.watch(wgerCatalogProvider);
    final categories = <int, String>{
      12: l10n.categoryBack,
      9: l10n.categoryLegs,
      11: l10n.categoryChest,
      8: l10n.categoryArms,
      13: l10n.categoryShoulders,
      10: l10n.categoryAbs,
      14: l10n.categoryCalves,
      15: l10n.categoryCardio,
    };
    return ToneScreen(
      title: l10n.exerciseLibrary,
      showAppBar: false,
      body: Padding(
        padding: const EdgeInsets.fromLTRB(Space.lg, Space.xs, Space.lg, 0),
        child: Column(
          children: [
            TextField(
              decoration: InputDecoration(
                hintText: l10n.searchExercises,
                suffixIcon: const Padding(
                  padding: EdgeInsets.all(Space.md),
                  child: ToneIcon('search'),
                ),
              ),
              textInputAction: TextInputAction.search,
              onChanged: (value) =>
                  setState(() => query = _searchKey(value.trim())),
            ),
            if (category case final selected?)
              ListTile(
                leading: const ToneIcon('left-arrow', size: 16),
                title: Text(categories[selected]!),
                onTap: () => setState(() => category = null),
              ),
            Expanded(
              child: catalog.when(
                loading: () => const ToneLoading(),
                error: (_, _) => Center(
                  child: TextButton(
                    onPressed: () => ref.invalidate(wgerCatalogProvider),
                    child: Text(l10n.retry),
                  ),
                ),
                data: (rows) {
                  final exercises = rows.values;
                  if (category == null && query.isEmpty) {
                    return ListView.separated(
                      padding: const EdgeInsets.only(top: Space.lg),
                      itemCount: categories.length,
                      separatorBuilder: (_, _) => const Divider(),
                      itemBuilder: (context, index) {
                        final group = categories.entries.elementAt(index);
                        return _CategoryRow(
                          index: index + 1,
                          title: group.value,
                          count: l10n.exerciseCount(
                            exercises
                                .where((e) => e.category == group.key)
                                .length,
                          ),
                          onTap: () => setState(() => category = group.key),
                        );
                      },
                    );
                  }
                  final matches =
                      exercises
                          .where(
                            (e) =>
                                (category == null || e.category == category) &&
                                e.names.values.any(
                                  (t) => _searchKey(t.name).contains(query),
                                ),
                          )
                          .toList()
                        ..sort(
                          (a, b) => a
                              .text(locale)
                              .name
                              .compareTo(b.text(locale).name),
                        );
                  if (matches.isEmpty) {
                    return EmptyState(l10n.noExerciseResults);
                  }
                  return ListView.separated(
                    scrollCacheExtent: const ScrollCacheExtent.pixels(320),
                    itemCount: matches.length,
                    separatorBuilder: (_, _) => const Divider(indent: 72),
                    itemBuilder: (context, index) {
                      final exercise = matches[index];
                      final name = exercise.text(locale).name;
                      return ListTile(
                        key: ValueKey(exercise.key),
                        leading: exercise.image == null
                            ? null
                            : ExerciseThumbnail(
                                exercise.image,
                                semanticLabel: name,
                              ),
                        title: Text(name),
                        subtitle: Text(
                          categories[exercise.category] ?? l10n.exerciseLibrary,
                        ),
                        trailing: const ToneIcon('right-arrow', size: 14),
                        onTap: () async {
                          FocusManager.instance.primaryFocus?.unfocus();
                          final id = await showModalBottomSheet<String>(
                            context: context,
                            showDragHandle: true,
                            useSafeArea: true,
                            isScrollControlled: true,
                            builder: (_) => _ExerciseDetails(exercise),
                          );
                          if (id != null && context.mounted) {
                            final l10n = AppLocalizations.of(context);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(l10n.exerciseAdded),
                                action: SnackBarAction(
                                  label: l10n.routine,
                                  onPressed: () => context.go(
                                    Uri(
                                      path: '/workout',
                                      queryParameters: {'day': id},
                                    ).toString(),
                                  ),
                                ),
                              ),
                            );
                          }
                        },
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    required this.index,
    required this.title,
    required this.count,
    required this.onTap,
  });

  final int index;
  final String title;
  final String count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = theme.extension<ToneColors>()!;
    return Semantics(
      button: true,
      label: '$title, $count',
      child: InkWell(
        borderRadius: BorderRadius.circular(Corners.medium),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.md),
          child: Row(
            children: [
              SizedBox(
                width: 34,
                child: Text(
                  index.toString().padLeft(2, '0'),
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: tone.muted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleLarge),
                    const SizedBox(height: Space.xs),
                    Text(count, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
              const ToneIcon('right-arrow', size: 18),
            ],
          ),
        ),
      ),
    );
  }
}

String _searchKey(String input) => input
    .toLowerCase()
    .replaceAll(RegExp('[áàäâ]'), 'a')
    .replaceAll(RegExp('[éèëê]'), 'e')
    .replaceAll(RegExp('[íìïî]'), 'i')
    .replaceAll(RegExp('[óòöô]'), 'o')
    .replaceAll(RegExp('[úùüû]'), 'u')
    .replaceAll('ñ', 'n');

class _ExerciseDetails extends ConsumerStatefulWidget {
  const _ExerciseDetails(this.exercise);
  final WgerExercise exercise;

  @override
  ConsumerState<_ExerciseDetails> createState() => _ExerciseDetailsState();
}

class _ExerciseDetailsState extends ConsumerState<_ExerciseDetails> {
  late CalendarDate date;
  int reps = 10;
  int sets = 2;
  bool sides = false;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    date = ref.read(selectedDateProvider);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final exercise = widget.exercise;
    final text = exercise.text(Localizations.localeOf(context).languageCode);
    return FractionallySizedBox(
      heightFactor: .85,
      child: InsetList(
        children: [
          Text(text.name, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: Space.sm),
          WgerDemo(exercise),
          const SizedBox(height: Space.md),
          ToneCard(
            padding: const EdgeInsets.symmetric(horizontal: Space.md),
            child: ListTile(
              title: Text(l10n.date),
              subtitle: Text(date.format(DateFormat.yMMMd(l10n.localeName))),
              trailing: const ToneIcon('calendar'),
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: date.local,
                  firstDate: DateTime(1900),
                  lastDate: DateTime(2200, 12, 31),
                );
                if (mounted && picked != null) {
                  setState(() => date = CalendarDate.fromLocal(picked));
                }
              },
            ),
          ),
          const SizedBox(height: Space.md),
          ToneCard(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.md,
              vertical: Space.sm,
            ),
            child: Column(
              children: [
                _Stepper(
                  label: l10n.reps,
                  value: reps,
                  max: 200,
                  onChanged: (value) => setState(() => reps = value),
                ),
                const Divider(),
                _Stepper(
                  label: l10n.sets,
                  value: sets,
                  max: 30,
                  onChanged: (value) => setState(() => sets = value),
                ),
              ],
            ),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.perSideOption),
            value: sides,
            onChanged: (value) => setState(() => sides = value ?? false),
          ),
          FilledButton.icon(
            onPressed: busy ? null : _add,
            icon: ToneIcon(
              'plus',
              color: Theme.of(context).colorScheme.onPrimary,
            ),
            label: Text(l10n.addToRoutine),
          ),
          if (text.description case final details?)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(l10n.technique),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(details),
                if (text.license case final license?)
                  Text('${text.author} · wger · ${wgerLicense(license)}'),
              ],
            ),
          TextButton(
            onPressed: () => launchUrl(
              Uri.parse(exercise.source),
              mode: LaunchMode.externalApplication,
            ),
            child: Text(l10n.catalogSource),
          ),
        ],
      ),
    );
  }

  Future<void> _add() async {
    final exercise = widget.exercise;
    final l10n = AppLocalizations.of(context);
    setState(() => busy = true);
    try {
      final id = await ref
          .read(programRepositoryProvider)
          .addCustomExercise(
            date: date,
            exerciseId: exercise.key,
            source: exercise.source,
            english: exercise.text('en').name,
            spanish: exercise.text('es').name,
            sets: sets,
            reps: reps,
            perSide: sides,
          );
      if (mounted) {
        ref.read(selectedDateProvider.notifier).select(date);
        Navigator.pop(context, id);
      }
    } on FormatException {
      if (mounted) showMessage(context, l10n.routineStartedError);
    } on Exception {
      if (mounted) showMessage(context, l10n.couldNotSave);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.label,
    required this.value,
    required this.max,
    required this.onChanged,
  });
  final String label;
  final int value, max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Text(label)),
      IconButton(
        tooltip: '− $label',
        onPressed: value <= 1 ? null : () => onChanged(value - 1),
        icon: const ToneIcon('minus', size: 18),
      ),
      SizedBox(
        width: 48,
        child: Text(
          '$value',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleLarge,
        ),
      ),
      IconButton(
        tooltip: '+ $label',
        onPressed: value >= max ? null : () => onChanged(value + 1),
        icon: const ToneIcon('plus', size: 18),
      ),
    ],
  );
}
