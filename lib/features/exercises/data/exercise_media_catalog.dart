sealed class ExerciseMedia {
  const ExerciseMedia();
}

final class LocalExerciseIllustration extends ExerciseMedia {
  const LocalExerciseIllustration(this.asset);
  final String asset;
}

final class VerifiedExerciseVideo extends ExerciseMedia {
  const VerifiedExerciseVideo({
    required this.exercise,
    required this.url,
    required this.sha256,
    required this.bytes,
    required this.author,
  });

  final String exercise, url, sha256, author;
  final int bytes;
  static const license = 'CC BY-SA 4.0';
  static const licenseUrl = 'https://creativecommons.org/licenses/by-sa/4.0/';

  WgerMedia get resource => WgerMedia(
    exercise: exercise,
    url: url,
    author: author,
    licenseId: 2,
    video: true,
    bytes: bytes,
    digest: sha256,
  );
}

class WgerMedia {
  const WgerMedia({
    required this.exercise,
    required this.url,
    required this.author,
    required this.licenseId,
    required this.video,
    this.bytes,
    this.digest,
  });
  final String exercise, url, author;
  final int licenseId;
  final bool video;
  final int? bytes;
  final String? digest;

  String get license => wgerLicense(licenseId);
  String get licenseUrl => switch (licenseId) {
    1 => 'https://creativecommons.org/licenses/by-sa/3.0/',
    3 => 'https://creativecommons.org/publicdomain/zero/1.0/',
    4 => 'https://creativecommons.org/licenses/by/4.0/',
    _ => 'https://creativecommons.org/licenses/by-sa/4.0/',
  };
}

String wgerLicense(int id) => switch (id) {
  1 => 'CC BY-SA 3.0',
  3 => 'CC0 1.0',
  4 => 'CC BY 4.0',
  _ => 'CC BY-SA 4.0',
};

const remoteExerciseMediaEnabled = bool.fromEnvironment(
  'ENABLE_REMOTE_EXERCISE_MEDIA',
  defaultValue: true,
);

const exerciseMedia = <String, ExerciseMedia>{
  'db-floor-press': LocalExerciseIllustration(
    'assets/exercises/floor_press.svg',
  ),
  'db-hammer-curl': VerifiedExerciseVideo(
    exercise: 'db-hammer-curl',
    url: 'https://wger.de/media/exercise-video/272/90caa959-13da-4620-94cb-d99212158bb8.mp4',
    sha256: '7c3585cb5484930782fbcfea5fc5604574981c053430a297bf32f1451c08da65',
    bytes: 5632860,
    author: 'Goulart',
  ),
  'lateral-raise': VerifiedExerciseVideo(
    exercise: 'lateral-raise',
    url: 'https://wger.de/media/exercise-video/348/db747ec0-6f38-4735-a0e4-5e5048a7536c.mp4',
    sha256: '38801f8ac28dd7e5dfc7f3e9f9abafd127985a3a12c6b128eb4986d28838560f',
    bytes: 14316905,
    author: 'Goulart',
  ),
};
