import 'package:intl/intl.dart';

import '../../features/exercises/domain/prescription.dart';
import '../../features/settings/data/preferences.dart';
import '../../l10n/app_localizations.dart';

String activityLabel(AppLocalizations l10n, String code) => switch (code) {
  'F-A' => l10n.fullBody('A'),
  'F-B' => l10n.fullBody('B'),
  'U-A' => l10n.upperBody('A'),
  'U-B' => l10n.upperBody('B'),
  'L-A' => l10n.lowerBody('A'),
  'L-B' => l10n.lowerBody('B'),
  'Mobility' => l10n.mobility,
  'Recovery' => l10n.recovery,
  'Walk' => l10n.walk,
  'Rest' => l10n.restDay,
  'Custom' => l10n.routine,
  _ => code,
};

String? activityDetails(AppLocalizations l10n, String code) => switch (code) {
  'Mobility' => l10n.mobilityDetails,
  'Recovery' => l10n.recoveryDetails,
  'Walk' => l10n.walkDetails,
  'Rest' => l10n.restDayDetails,
  _ => null,
};

String phaseLabel(AppLocalizations l10n, String phase) {
  final parts = phase.split(' ');
  return switch (parts.first) {
    'Foundation' => l10n.foundationPhase(parts[1]),
    'Base' => l10n.basePhase(parts[1]),
    'Build' => l10n.buildPhase,
    'Specialize' => l10n.specializePhase,
    _ => phase,
  };
}

String quantityLabel(AppLocalizations l10n, QuantityRange range) {
  final number = NumberFormat.decimalPattern(l10n.localeName);
  final bounds = range.min == range.max
      ? number.format(range.min)
      : '${number.format(range.min)}–${number.format(range.max)}';
  final text = switch (range.unit) {
    QuantityUnit.seconds => l10n.secondsValue(bounds),
    QuantityUnit.minutes => l10n.minutesValue(bounds),
    _ => bounds,
  };
  return switch (range.scope) {
    QuantityScope.side => l10n.perSide(text),
    QuantityScope.hand => l10n.perHand(text),
    QuantityScope.whole => text,
  };
}

String targetLabel(AppLocalizations l10n, Prescription plan) =>
    plan.targets.map((range) => quantityLabel(l10n, range)).join(' / ');

String loadKindLabel(AppLocalizations l10n, LoadKind kind) => switch (kind) {
  LoadKind.bodyweight => l10n.bodyweight,
  LoadKind.gripper => l10n.gripper,
  LoadKind.unloaded => l10n.unloaded,
  LoadKind.bottle => l10n.bottle,
  LoadKind.dumbbellSingle => l10n.dumbbellSingle,
  LoadKind.dumbbellPerHand => l10n.dumbbellPerHand,
  LoadKind.dumbbellShared => l10n.dumbbellShared,
  LoadKind.dumbbellPerThigh => l10n.dumbbellPerThigh,
  LoadKind.barbellTotal => l10n.barbellTotal,
};

enum MeasurementUnit {
  mass('kg', 'lb', 2.20462262185),
  length('cm', 'in', 1 / 2.54);

  const MeasurementUnit(this.metricSymbol, this.imperialSymbol, this.factor);
  final String metricSymbol, imperialSymbol;
  final double factor;

  String symbol(UnitSystem units) =>
      units == UnitSystem.metric ? metricSymbol : imperialSymbol;
  double display(double value, UnitSystem units) =>
      units == UnitSystem.metric ? value : value * factor;
  double canonical(double value, UnitSystem units) =>
      units == UnitSystem.metric ? value : value / factor;
}

String displayNumber(double value, String locale) =>
    NumberFormat.decimalPatternDigits(
      locale: locale,
      decimalDigits: 2,
    ).format(value).replaceFirst(RegExp(r'([.,]00|(?<=[.,]\d)0)$'), '');

double? readDecimal(String input) {
  final normalized = input.trim();
  if (!RegExp(r'^\d+(?:[.,]\d+)?$').hasMatch(normalized)) return null;
  final number = double.tryParse(normalized.replaceAll(',', '.'));
  return number != null && number.isFinite ? number : null;
}
