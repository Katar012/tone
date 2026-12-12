# TONE development

- Flutter 3.50.3 / Dart 3.14.3, Android application ID `com.katar012.tone`.
- Keep the three persistent branches: Calendar, Exercises and Routine. Progress and Settings live in the bottom overflow menu.
- Use Riverpod, go_router and the shared dark-first theme. Add English and Spanish ARB messages together. Program translations use stable content IDs.
- Preserve calendar dates as local civil dates and event timestamps in UTC. Keep the original plan separate from user logs. Do not add cloud services.
- Keep the private workbook, inventory, baseline, databases, exports and signing credentials out of Git. Regenerate only the allowlisted program seed.
- Run `flutter pub get`, `flutter gen-l10n`, `dart format`, `flutter analyze`, `flutter test` and `flutter build apk --debug` as applicable.
- Use scoped Conventional Commits from an integrated baseline. Keep `main` stable and report what was actually tested.
