import 'dart:convert';

enum QuantityUnit { reps, seconds, minutes, rir }

enum QuantityScope { whole, side, hand }

final class QuantityRange {
  const QuantityRange(this.min, this.max, this.unit, this.scope, this.source);

  factory QuantityRange.fromJson(Map<String, Object?> json) => QuantityRange(
    json['min']! as int,
    json['max']! as int,
    QuantityUnit.values.byName(json['unit']! as String),
    QuantityScope.values.byName(json['scope']! as String),
    json['source']! as String,
  );

  final int min, max;
  final QuantityUnit unit;
  final QuantityScope scope;
  final String source;
}

enum LoadKind {
  bodyweight,
  gripper,
  unloaded,
  bottle,
  dumbbellSingle,
  dumbbellPerHand,
  dumbbellShared,
  dumbbellPerThigh,
  barbellTotal;

  bool get weighted => switch (this) {
    dumbbellSingle ||
    dumbbellPerHand ||
    dumbbellShared ||
    dumbbellPerThigh ||
    barbellTotal ||
    bottle => true,
    _ => false,
  };
}

final class LoadOption {
  const LoadOption(this.kind, this.count, this.minKg, this.maxKg);

  factory LoadOption.fromJson(Map<String, Object?> json) => LoadOption(
    LoadKind.values.byName(json['kind']! as String),
    json['count'] as int?,
    (json['minKg'] as num?)?.toDouble(),
    (json['maxKg'] as num?)?.toDouble(),
  );

  final LoadKind kind;
  final int? count;
  final double? minKg, maxKg;
}

final class Prescription {
  factory Prescription.fromEncoded(String encoded) =>
      Prescription.fromJson(jsonDecode(encoded) as Map<String, Object?>);

  factory Prescription.fromJson(Map<String, Object?> json) {
    final load = json['load']! as Map<String, Object?>;
    return Prescription._(
      List.unmodifiable(
        (json['targets']! as List<Object?>).cast<Map<String, Object?>>().map(
          QuantityRange.fromJson,
        ),
      ),
      QuantityRange.fromJson(json['rest']! as Map<String, Object?>),
      List.unmodifiable(
        (load['options']! as List<Object?>).cast<Map<String, Object?>>().map(
          LoadOption.fromJson,
        ),
      ),
      load['source']! as String,
      json['rir'] == null
          ? null
          : QuantityRange.fromJson(json['rir']! as Map<String, Object?>),
    );
  }

  const Prescription._(
    this.targets,
    this.rest,
    this.loadOptions,
    this.sourceLoad,
    this.rir,
  );
  final List<QuantityRange> targets;
  final QuantityRange rest;
  final List<LoadOption> loadOptions;
  final String sourceLoad;
  final QuantityRange? rir;
}
