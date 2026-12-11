import 'package:material_ui/material_ui.dart';

import '../../../core/database/tone_database.dart';
import '../../../core/localization/formatting.dart';
import '../../../design_system/theme/tone_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../exercises/domain/prescription.dart';
import '../../schedule/data/program_repository.dart';
import '../../settings/data/preferences.dart';
import '../data/workout_repository.dart';

typedef SetEdit = ({SetStatus? status, SetPerformance? data});

Future<SetEdit?> editSet(
  BuildContext context,
  ExercisePlan exercise,
  UnitSystem units,
  SetLog? log,
) => showModalBottomSheet<SetEdit>(
  context: context,
  useSafeArea: true,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (_) => _SetEditor(exercise: exercise, units: units, log: log),
);

class _SetEditor extends StatefulWidget {
  const _SetEditor({
    required this.exercise,
    required this.units,
    required this.log,
  });
  final ExercisePlan exercise;
  final UnitSystem units;
  final SetLog? log;

  @override
  State<_SetEditor> createState() => _SetEditorState();
}

class _SetEditorState extends State<_SetEditor> {
  final form = GlobalKey<FormState>();
  final input = <String, String>{};
  LoadKind? load;

  @override
  void initState() {
    super.initState();
    if (widget.log?.loadKind case final kind?)
      load = LoadKind.values.byName(kind);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final prescription = Prescription.fromEncoded(
      widget.exercise.plan.prescription,
    );
    final opts = {
      for (final opt in prescription.loadOptions) opt.kind,
      LoadKind.bodyweight,
      ?load,
    };
    final unit = MeasurementUnit.mass;
    final kg = widget.log?.kg;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: FractionallySizedBox(
          heightFactor: 0.82,
          child: Form(
            key: form,
            child: ListView(
              padding: const EdgeInsets.all(Space.lg),
              children: [
                Text(
                  l10n.editSet,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                if (prescription.targets.any(
                  (r) => r.unit == QuantityUnit.reps,
                ))
                  _number('reps', l10n.actualReps, widget.log?.reps),
                if (prescription.targets.any(
                  (r) => r.unit == QuantityUnit.seconds,
                ))
                  _number('duration', l10n.actualDuration, widget.log?.seconds),
                DropdownButtonFormField<LoadKind?>(
                  initialValue: load,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: l10n.loadConvention),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('—')),
                    for (final kind in opts)
                      DropdownMenuItem(
                        value: kind,
                        child: Text(loadKindLabel(l10n, kind)),
                      ),
                  ],
                  onChanged: (value) => setState(() => load = value),
                ),
                if (load?.weighted ?? false)
                  TextFormField(
                    initialValue: kg == null
                        ? null
                        : displayNumber(
                            unit.display(kg, widget.units),
                            l10n.localeName,
                          ).replaceAll(
                            l10n.localeName.startsWith('es') ? '.' : ',',
                            '',
                          ),
                    decoration: InputDecoration(
                      labelText: l10n.load,
                      suffixText: unit.symbol(widget.units),
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    validator: (text) =>
                        text == null ||
                            text.trim().isEmpty ||
                            readDecimal(text) != null
                        ? null
                        : l10n.invalidNumber,
                    onSaved: (value) => input['load'] = value?.trim() ?? '',
                  ),
                _number('rir', l10n.rir, widget.log?.rir),
                _number('knee', l10n.kneeDiscomfort, widget.log?.knee, max: 10),
                TextFormField(
                  initialValue: widget.log?.notes,
                  decoration: InputDecoration(labelText: l10n.notes),
                  maxLength: 1000,
                  onSaved: (value) => input['notes'] = value?.trim() ?? '',
                ),
                FilledButton(
                  onPressed: _submit,
                  child: Text(
                    widget.log == null ? l10n.completeSet : l10n.save,
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context, (
                    status: SetStatus.skipped,
                    data: null,
                  )),
                  child: Text(l10n.skipSet),
                ),
                if (widget.log != null)
                  TextButton(
                    onPressed: () =>
                        Navigator.pop(context, (status: null, data: null)),
                    child: Text(l10n.clearSet),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _number(String key, String label, int? value, {int max = 86400}) =>
      TextFormField(
        initialValue: value?.toString(),
        keyboardType: TextInputType.number,
        decoration: InputDecoration(labelText: label),
        onSaved: (value) => input[key] = value?.trim() ?? '',
        validator: (text) {
          if (text == null || text.trim().isEmpty) return null;
          final number = int.tryParse(text.trim());
          return number == null || number < 0 || number > max
              ? AppLocalizations.of(context).invalidNumber
              : null;
        },
      );

  void _submit() {
    final fields = form.currentState!;
    if (!fields.validate()) return;
    fields.save();
    final value = readDecimal(input['load'] ?? '');
    final notes = input['notes'];
    final original = widget.log?.kg;
    final mass = MeasurementUnit.mass;
    final shown = original == null
        ? null
        : mass.display(original, widget.units);
    final canonical = value == null || !(load?.weighted ?? false)
        ? null
        : shown != null && (shown - value).abs() < 0.005
        ? original
        : mass.canonical(value, widget.units);
    final SetPerformance result = (
      reps: int.tryParse(input['reps'] ?? ''),
      seconds: int.tryParse(input['duration'] ?? ''),
      kg: canonical,
      loadKind: load,
      rir: int.tryParse(input['rir'] ?? ''),
      knee: int.tryParse(input['knee'] ?? ''),
      notes: notes == null || notes.isEmpty ? null : notes,
    );
    Navigator.pop<SetEdit>(context, (
      status: SetStatus.completed,
      data: result,
    ));
  }
}
