# Development

Use Flutter **3.50.3** (Dart **3.14.3**), JDK **17**, Android SDK Platform **36** and Build Tools **36.0.0**. Run `flutter doctor -v`, `flutter doctor --android-licenses` and `adb devices`. Use the checked-in Gradle 9.5.0 wrapper and template AGP 9.3.1. Android 7.0 (API 24) is the minimum. `com.katar012.tone` is provisional until published.

```sh
flutter pub get
dart run build_runner build
flutter gen-l10n
flutter analyze --fatal-infos
flutter test
flutter build apk --debug
```

The debug APK is `build/app/outputs/flutter-apk/app-debug.apk`. Android Studio or the SDK command-line tools can create an API 36 emulator. Desktop and browser toolchain warnings from `flutter doctor` do not apply.

The project caps Gradle at two workers so Android builds can share a workstation with the desktop. Running the emulator is optional for APK compilation.

Dart MCP is optional. If your harness supports it, register the official `dart mcp-server`; it is not required for builds or runtime.
