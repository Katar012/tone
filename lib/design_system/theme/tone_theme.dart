import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

abstract final class Space {
  static const xs = 4.0, sm = 8.0, md = 12.0, lg = 16.0;
  static const xl = 24.0, xxl = 32.0;
}

abstract final class Corners {
  static const small = 6.0, medium = 10.0, large = 16.0;
}

const quickMotion = Duration(milliseconds: 150);

@immutable
class ToneColors extends ThemeExtension<ToneColors> {
  const ToneColors({
    required this.secondaryBackground,
    required this.raised,
    required this.muted,
    required this.positive,
    required this.chart,
    required this.grid,
  });

  final Color secondaryBackground, raised, muted, positive, chart, grid;
  static const brandYellow = Color(0xFFFBC503);
  Color get calendarAccent =>
      chart.computeLuminance() > 0.5 ? brandYellow : const Color(0xFF795900);

  static const dark = ToneColors(
    secondaryBackground: Color(0xFF101011),
    raised: Color(0xFF28282B),
    muted: Color(0xFF8B8B91),
    positive: Color(0xFF49D69D),
    chart: Color(0xFFF5F5F5),
    grid: Color(0xFF29292C),
  );
  static const light = ToneColors(
    secondaryBackground: Color(0xFFF0F0F1),
    raised: Color(0xFFE7E7E9),
    muted: Color(0xFF5E5E65),
    positive: Color(0xFF167650),
    chart: Color(0xFF242427),
    grid: Color(0xFFDDDDDF),
  );

  @override
  ToneColors copyWith({
    Color? secondaryBackground,
    Color? raised,
    Color? muted,
    Color? positive,
    Color? chart,
    Color? grid,
  }) => ToneColors(
    secondaryBackground: secondaryBackground ?? this.secondaryBackground,
    raised: raised ?? this.raised,
    muted: muted ?? this.muted,
    positive: positive ?? this.positive,
    chart: chart ?? this.chart,
    grid: grid ?? this.grid,
  );

  @override
  ToneColors lerp(ToneColors? other, double t) => other == null
      ? this
      : ToneColors(
          secondaryBackground: Color.lerp(
            secondaryBackground,
            other.secondaryBackground,
            t,
          )!,
          raised: Color.lerp(raised, other.raised, t)!,
          muted: Color.lerp(muted, other.muted, t)!,
          positive: Color.lerp(positive, other.positive, t)!,
          chart: Color.lerp(chart, other.chart, t)!,
          grid: Color.lerp(grid, other.grid, t)!,
        );
}

ThemeData toneTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final background = dark ? const Color(0xFF080808) : const Color(0xFFFAFAFA);
  final foreground = dark ? const Color(0xFFF5F5F5) : const Color(0xFF171719);
  final surface = dark ? const Color(0xFF1B1B1D) : const Color(0xFFFFFFFF);
  final colors =
      ColorScheme.fromSeed(
        seedColor: foreground,
        brightness: brightness,
        dynamicSchemeVariant: DynamicSchemeVariant.monochrome,
      ).copyWith(
        surface: surface,
        primary: foreground,
        onPrimary: background,
        onSurface: foreground,
        onSurfaceVariant: dark
            ? const Color(0xFFA5A5AB)
            : const Color(0xFF55555B),
        error: dark ? const Color(0xFFED6669) : const Color(0xFF9C2427),
      );
  final base = ThemeData(
    colorScheme: colors,
    fontFamily: 'ArgentumSans',
    scaffoldBackgroundColor: background,
    extensions: [dark ? ToneColors.dark : ToneColors.light],
  );
  return base.copyWith(
    appBarTheme: AppBarThemeData(
      backgroundColor: background,
      foregroundColor: foreground,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      titleTextStyle: base.textTheme.headlineSmall?.copyWith(
        color: foreground,
        fontSize: 26,
        fontWeight: FontWeight.w700,
      ),
      systemOverlayStyle: toneOverlays(brightness),
    ),
    textTheme: base.textTheme.copyWith(
      displaySmall: base.textTheme.displaySmall?.copyWith(
        fontSize: 48,
        fontWeight: FontWeight.w300,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Corners.medium),
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
    ),
    listTileTheme: const ListTileThemeData(
      contentPadding: EdgeInsets.zero,
      minTileHeight: 48,
    ),
    inputDecorationTheme: const InputDecorationThemeData(
      border: UnderlineInputBorder(),
    ),
  );
}

SystemUiOverlayStyle toneOverlays(Brightness brightness) =>
    (brightness == Brightness.dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark)
        .copyWith(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarContrastEnforced: false,
        );
