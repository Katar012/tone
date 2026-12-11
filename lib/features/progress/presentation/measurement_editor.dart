import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/localization/formatting.dart';
import '../../../design_system/components/feedback.dart';
import '../../../design_system/theme/tone_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../schedule/domain/calendar_date.dart';
import '../../settings/data/preferences.dart';
import '../data/progress_repository.dart';

String metricLabel(AppLocalizations l10n, Metric metric) => switch (metric) {
  Metric.weight => l10n.weight,
  Metric.waist => l10n.waist,
  Metric.chest => l10n.chest,
  Metric.armLeft => l10n.armLeft,
  Metric.armRight => l10n.armRight,
  Metric.forearmLeft => l10n.forearmLeft,
  Metric.forearmRight => l10n.forearmRight,
  Metric.thighLeft => l10n.thighLeft,
  Metric.thighRight => l10n.thighRight,
  Metric.calfLeft => l10n.calfLeft,
  Metric.calfRight => l10n.calfRight,
  Metric.height => l10n.height,
  Metric.bmi => l10n.bmi,
};

Future<void> openMeasurementEditor(
  BuildContext context,
  UnitSystem units,
  Metric selected, {
  MeasurementEntry? entry,
}) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  useSafeArea: true,
  isScrollControlled: true,
  builder: (_) =>
      _MeasurementEditor(units: units, selected: selected, entry: entry),
);

class _MeasurementEditor extends ConsumerStatefulWidget {
  const _MeasurementEditor({
    required this.units,
    required this.selected,
    this.entry,
  });
  final UnitSystem units;
  final Metric selected;
  final MeasurementEntry? entry;

  @override
  ConsumerState<_MeasurementEditor> createState() => _MeasurementEditorState();
}

class _MeasurementEditorState extends ConsumerState<_MeasurementEditor> {
  final form = GlobalKey<FormState>();
  final values = <Metric, double>{};
  late CalendarDate date;
  String? notes;
  bool saving = false;

  @override
  void initState() {
    super.initState();
    final entry = widget.entry;
    date = entry == null
        ? CalendarDate.fromLocal(DateTime.now())
        : CalendarDate.parse(entry.record.date);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final format = DateFormat.yMMMd(l10n.localeName);
    final defaultMetric = widget.selected == Metric.bmi
        ? Metric.weight
        : widget.selected;
    final entry = widget.entry;
    final visible = {defaultMetric, ...?entry?.values.keys};
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: FractionallySizedBox(
        heightFactor: 0.84,
        child: Form(
          key: form,
          child: ListView(
            padding: const EdgeInsets.all(Space.lg),
            children: [
              Text(
                entry == null ? l10n.addMeasurement : l10n.editMeasurement,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              ListTile(
                title: Text(l10n.date),
                subtitle: Text(date.format(format)),
                onTap: () async {
                  final selected = await showDatePicker(
                    context: context,
                    initialDate: date.local,
                    firstDate: DateTime(1900),
                    lastDate: DateTime(2200, 12, 31),
                  );
                  if (mounted && selected != null) {
                    setState(() => date = CalendarDate.fromLocal(selected));
                  }
                },
              ),
              for (final metric in visible) _field(metric),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(l10n.measurements),
                initiallyExpanded: widget.selected == Metric.bmi,
                maintainState: true,
                children: [
                  for (final metric in Metric.values)
                    if (metric != Metric.bmi && !visible.contains(metric))
                      _field(metric),
                ],
              ),
              TextFormField(
                maxLength: 1000,
                initialValue: entry?.record.notes,
                decoration: InputDecoration(labelText: l10n.notes),
                onSaved: (text) => notes = text?.trim(),
              ),
              FilledButton(
                onPressed: saving ? null : _save,
                child: Text(l10n.save),
              ),
              if (entry != null)
                TextButton(
                  onPressed: saving
                      ? null
                      : () async {
                          if (await confirmAction(
                                context,
                                l10n.confirmDelete,
                                action: l10n.delete,
                              ) &&
                              context.mounted) {
                            await _commit(
                              () => ref
                                  .read(progressRepositoryProvider)
                                  .delete(entry.record.id),
                            );
                          }
                        },
                  child: Text(l10n.delete),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _field(Metric metric) {
    final l10n = AppLocalizations.of(context);
    final unit = metric.unit!;
    final original = widget.entry?.values[metric];
    final displayed = original == null
        ? null
        : unit.display(original, widget.units);
    final decimal = NumberFormat('0.##', l10n.localeName);
    final initial = displayed == null ? '' : decimal.format(displayed);
    return TextFormField(
      key: ValueKey(metric),
      initialValue: initial,
      decoration: InputDecoration(
        labelText: metricLabel(l10n, metric),
        suffixText: unit.symbol(widget.units),
      ),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      validator: (text) =>
          text == null || text.trim().isEmpty || (readDecimal(text) ?? 0) > 0
          ? null
          : l10n.invalidNumber,
      onSaved: (text) {
        final parsed = readDecimal(text ?? '');
        if (parsed == null) {
          values.remove(metric);
        } else {
          values[metric] = original != null && text?.trim() == initial
              ? original
              : unit.canonical(parsed, widget.units);
        }
      },
    );
  }

  Future<void> _save() async {
    if (!form.currentState!.validate()) return;
    form.currentState!.save();
    if (values.isEmpty) {
      showMessage(context, AppLocalizations.of(context).invalidMeasurement);
      return;
    }
    await _commit(
      () => ref
          .read(progressRepositoryProvider)
          .save(
            date,
            values,
            id: widget.entry?.record.id,
            notes: notes?.isNotEmpty == true ? notes : null,
          ),
    );
  }

  Future<void> _commit(Future<void> Function() save) async {
    setState(() => saving = true);
    try {
      await save();
      if (mounted) Navigator.pop(context);
    } on Exception {
      if (mounted) {
        setState(() => saving = false);
        showMessage(context, AppLocalizations.of(context).couldNotSave);
      }
    }
  }
}
