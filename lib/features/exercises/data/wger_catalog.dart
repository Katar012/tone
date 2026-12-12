import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'exercise_media_catalog.dart';

final wgerCatalogProvider = FutureProvider<Map<String, WgerExercise>>((
  ref,
) async {
  final raw = await rootBundle.loadString('assets/exercises/wger.v1.json');
  return compute(_decode, raw);
});

typedef WgerText = ({
  String name,
  String? description,
  String? author,
  int? license,
});

class WgerExercise {
  const WgerExercise(
    this.id,
    this.category,
    this.names,
    this.image,
    this.video,
  );
  final int id, category;
  final Map<String, WgerText> names;
  final WgerMedia? image, video;

  String get key => 'wger-$id';
  String get source => 'https://wger.de/en/exercise/$id/view/';
  WgerText text(String locale) =>
      names[locale] ?? names['en'] ?? names.values.first;
}

Map<String, WgerExercise> _decode(String raw) {
  final data = jsonDecode(raw) as Map<String, Object?>;
  final exercises = <String, WgerExercise>{};
  for (final item
      in (data['entries']! as List<Object?>).cast<Map<String, Object?>>()) {
    final id = item['id']! as int;
    final names = <String, WgerText>{};
    for (final translation
        in (item['names']! as Map<String, Object?>).entries) {
      final entry = translation.value! as Map<String, Object?>;
      names[translation.key] = (
        name: entry['name']! as String,
        description: entry['description'] as String?,
        author: entry['author'] as String?,
        license: entry['license'] as int?,
      );
    }
    WgerMedia? media(String kind) {
      final ref = item[kind] as Map<String, Object?>?;
      return ref == null
          ? null
          : WgerMedia(
              exercise: 'wger-$id',
              url: ref['url']! as String,
              author: ref['author']! as String,
              licenseId: ref['license']! as int,
              video: kind == 'video',
              bytes: ref['bytes'] as int?,
            );
    }

    final category = switch (item['category']) {
      final int id => id,
      {'id': final int id} => id,
      _ => throw FormatException('Invalid wger category for exercise $id'),
    };
    final image = media('image');
    final video = media('video');
    if (image == null && video == null) continue;
    final exercise = WgerExercise(id, category, names, image, video);
    exercises[exercise.key] = exercise;
  }
  return exercises;
}
