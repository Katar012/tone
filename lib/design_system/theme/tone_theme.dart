import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

abstract final class Space {
  static const xs = 4.0, sm = 8.0, md = 12.0, lg = 16.0;
  static const xl = 24.0, xxl = 32.0, xxxl = 48.0;
}

abstract final class Corners {
  static const small = 8.0, medium = 14.0, large = 22.0, pill = 999.0;
}

const quickMotion = Duration(milliseconds: 180);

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
    secondaryBackground: Color(0xFF121214),
    raised: Color(0xFF222225),
    muted: Color(0xFF96969E),
    positive: Color(0xFF49D69D),
    chart: Color(0xFFECECEF),
    grid: Color(0xFF2B2B2F),
  );
  static const light = ToneColors(
    secondaryBackground: Color(0xFFF0F0EE),
    raised: Color(0xFFE5E5E2),
    muted: Color(0xFF626269),
    positive: Color(0xFF167650),
    chart: Color(0xFF242427),
    grid: Color(0xFFD8D8D5),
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
  final background = dark ? const Color(0xFF09090A) : const Color(0xFFF8F8F6);
  final foreground = dark ? const Color(0xFFF4F4F2) : const Color(0xFF171719);
  final surface = dark ? const Color(0xFF171719) : const Color(0xFFFFFFFF);
  final colors =
      ColorScheme.fromSeed(
        seedColor: ToneColors.brandYellow,
        brightness: brightness,
        dynamicSchemeVariant: DynamicSchemeVariant.monochrome,
      ).copyWith(
        surface: surface,
        primary: ToneColors.brandYellow,
        onPrimary: const Color(0xFF171719),
        secondary: foreground,
        onSecondary: background,
        onSurface: foreground,
        onSurfaceVariant: dark
            ? const Color(0xFFA6A6AE)
            : const Color(0xFF5B5B61),
        error: dark ? const Color(0xFFED6669) : const Color(0xFF9C2427),
      );
  final base = ThemeData(
    colorScheme: colors,
    fontFamily: 'ArgentumSans',
    scaffoldBackgroundColor: background,
    extensions: [dark ? ToneColors.dark : ToneColors.light],
    visualDensity: VisualDensity.standard,
  );
  return base.copyWith(
    appBarTheme: AppBarThemeData(
      backgroundColor: background,
      foregroundColor: foreground,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      toolbarHeight: 64,
      titleSpacing: Space.lg,
      titleTextStyle: base.textTheme.headlineSmall?.copyWith(
        color: foreground,
        fontSize: 24,
        height: 1,
        fontWeight: FontWeight.w700,
      ),
      systemOverlayStyle: toneOverlays(brightness),
    ),
    textTheme: base.textTheme.copyWith(
      headlineSmall: base.textTheme.headlineSmall?.copyWith(
        fontSize: 28,
        height: 1.05,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
      ),
      titleLarge: base.textTheme.titleLarge?.copyWith(
        fontSize: 20,
        height: 1.15,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.15,
      ),
      titleMedium: base.textTheme.titleMedium?.copyWith(
        fontSize: 16,
        height: 1.2,
        fontWeight: FontWeight.w700,
      ),
      bodyLarge: base.textTheme.bodyLarge?.copyWith(fontSize: 16, height: 1.35),
      bodyMedium: base.textTheme.bodyMedium?.copyWith(
        fontSize: 14,
        height: 1.35,
      ),
      bodySmall: base.textTheme.bodySmall?.copyWith(fontSize: 12, height: 1.3),
      labelLarge: base.textTheme.labelLarge?.copyWith(
        fontSize: 13,
        height: 1.15,
        fontWeight: FontWeight.w700,
      ),
      labelMedium: base.textTheme.labelMedium?.copyWith(
        fontSize: 11,
        height: 1.2,
        letterSpacing: 0.2,
      ),
      displaySmall: base.textTheme.displaySmall?.copyWith(
        fontSize: 46,
        height: 1,
        fontWeight: FontWeight.w300,
        letterSpacing: -1.2,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(
          horizontal: Space.lg,
          vertical: Space.md,
        ),
        foregroundColor: colors.onPrimary,
        backgroundColor: colors.primary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Corners.pill),
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(
          horizontal: Space.lg,
          vertical: Space.md,
        ),
        side: BorderSide(
          color: dark ? ToneColors.dark.grid : ToneColors.light.grid,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Corners.pill),
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: Space.md),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Corners.pill),
        ),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        minimumSize: const Size(44, 44),
        padding: const EdgeInsets.all(Space.sm),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Corners.medium),
        ),
      ),
    ),
    listTileTheme: ListTileThemeData(
      contentPadding: EdgeInsets.zero,
      minTileHeight: 52,
      titleTextStyle: base.textTheme.bodyLarge?.copyWith(
        color: foreground,
        fontWeight: FontWeight.w600,
      ),
      subtitleTextStyle: base.textTheme.bodySmall?.copyWith(
        color: colors.onSurfaceVariant,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Corners.medium),
      ),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: dark
          ? ToneColors.dark.secondaryBackground
          : ToneColors.light.secondaryBackground,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: Space.md,
        vertical: Space.md,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Corners.pill),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Corners.pill),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Corners.pill),
        borderSide: const BorderSide(color: ToneColors.brandYellow, width: 1.5),
      ),
      hintStyle: TextStyle(
        color: dark ? ToneColors.dark.muted : ToneColors.light.muted,
      ),
    ),
    dividerTheme: DividerThemeData(
      color: dark ? ToneColors.dark.grid : ToneColors.light.grid,
      space: 1,
      thickness: 1,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: surface,
      modalBackgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: dark ? ToneColors.dark.muted : ToneColors.light.muted,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(Corners.large),
        ),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Corners.large),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? ToneColors.dark.raised : ToneColors.light.raised,
      contentTextStyle: base.textTheme.bodyMedium?.copyWith(color: foreground),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Corners.medium),
      ),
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
