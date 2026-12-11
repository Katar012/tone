# TONE

An offline-first Flutter training log for Android.

- **Calendar** starts blank. Use **+** to add an exercise to the selected date. Hold a date to set or clear its label. Imported rest days stay unmarked.
- **Exercises** has the searchable wger catalog. Choose a movement, set the date, repetitions and sets, then add it to a routine. Names are available offline; media downloads only on request.
- **Routine** shows the selected workout and its inline rest timer. Set the duration with `−`, `+`, or by tapping the number before pressing Play. The duration is locked while the timer runs.
- Open **⋯** beside Routine for **Progress**, **Settings** and JSON backups. Settings also offers an explicit import of the bundled 52-week training plan. Existing installations keep their previous plan and workouts.

Use Flutter **3.50.3** and JDK **17**. See [development setup](docs/development.md), [program import](docs/workout-import.md) and [exercise sources](docs/exercise-sources.md).

```sh
flutter pub get
dart run build_runner build
flutter gen-l10n
flutter analyze --fatal-infos
flutter test
flutter build apk --debug
```

Debug APK: `build/app/outputs/flutter-apk/app-debug.apk`. Backups contain local training data and custom routines; they are not encrypted.
