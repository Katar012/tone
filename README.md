<p align="center">
  <img src="assets/branding/tone-logo-black.svg" alt="TONE" width="220">
</p>

<p align="center">
  Offline-first personal training for Android.
</p>

TONE is a quiet, local workout log for planning sessions, recording sets, tracking measurements, and reviewing progress without cloud accounts or subscriptions.

## What it includes

- Calendar-based training plan and custom routines
- Searchable exercise library with on-demand local caching
- Focused workout flow with rest timer and set logging
- Progress charts for measurements and training history
- JSON backup and restore
- English and Spanish localization
- Dark-first, restrained interface

## Tech stack

- Flutter **3.50.3** / Dart **3.14.3**
- Riverpod and GoRouter
- Drift with SQLite for local persistence
- `fl_chart` for progress visualizations
- Flutter Local Notifications for rest alerts
- Flutter SVG, video playback, and local bundled assets

## Development

```sh
flutter pub get
flutter gen-l10n
dart format .
flutter analyze
flutter test
flutter build apk --debug
```

## Release

Version **2.0.0** is available from the
[GitHub Releases](https://github.com/Katar012/tone/releases) page.

Release APKs are built with:

```sh
flutter build apk --release --split-per-abi
```

Backups contain private local training data and are not encrypted.
