import 'package:flutter/material.dart';

import 'cafe_config.dart';

/// The café's colours by role, from its [CafeConfig] — never hardcoded
/// here. Screens use `context.appColors.accent` etc., so they stay the
/// same whichever café the app is built for.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.cream,
    required this.creamLight,
    required this.ink,
    required this.inkMuted,
    required this.accent,
    required this.warmGrey,
  });

  factory AppColors.fromPalette(CafePalette palette) => AppColors(
    cream: palette.cream,
    creamLight: palette.creamLight,
    ink: palette.ink,
    inkMuted: palette.inkMuted,
    accent: palette.accent,
    warmGrey: palette.warmGrey,
  );

  final Color cream;
  final Color creamLight;
  final Color ink;
  final Color inkMuted;
  final Color accent;
  final Color warmGrey;

  @override
  AppColors copyWith({
    Color? cream,
    Color? creamLight,
    Color? ink,
    Color? inkMuted,
    Color? accent,
    Color? warmGrey,
  }) => AppColors(
    cream: cream ?? this.cream,
    creamLight: creamLight ?? this.creamLight,
    ink: ink ?? this.ink,
    inkMuted: inkMuted ?? this.inkMuted,
    accent: accent ?? this.accent,
    warmGrey: warmGrey ?? this.warmGrey,
  );

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    return AppColors(
      cream: Color.lerp(cream, other.cream, t)!,
      creamLight: Color.lerp(creamLight, other.creamLight, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      inkMuted: Color.lerp(inkMuted, other.inkMuted, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      warmGrey: Color.lerp(warmGrey, other.warmGrey, t)!,
    );
  }
}

/// Corner radii used across the app (from the design mockup).
abstract final class AppRadii {
  /// Hero cards (stamp card, rewards card).
  static const hero = 24.0;

  /// Ordinary cards and list panels.
  static const card = 20.0;
}

/// Builds the app's look from a [CafeConfig]: cream background, rounded
/// cards, pill buttons, the café's heading font for titles and its body
/// font for everything else.
ThemeData appTheme(CafeConfig config) {
  final colors = AppColors.fromPalette(config.colors);
  final heading = config.fonts.heading;

  final colorScheme =
      ColorScheme.fromSeed(
        seedColor: colors.accent,
        brightness: Brightness.light,
      ).copyWith(
        primary: colors.accent,
        onPrimary: colors.cream,
        surface: colors.cream,
        onSurface: colors.ink,
        onSurfaceVariant: colors.inkMuted,
        surfaceContainerHighest: colors.warmGrey,
      );

  // Body font everywhere; titles and big numbers in the heading font.
  final base = ThemeData(useMaterial3: true).textTheme.apply(
    fontFamily: config.fonts.body,
    bodyColor: colors.ink,
    displayColor: colors.ink,
  );
  TextStyle? headingStyle(TextStyle? style, double size) => style?.copyWith(
    fontFamily: heading,
    fontWeight: FontWeight.w700,
    fontSize: size,
    height: 1.1,
  );
  final textTheme = base.copyWith(
    displaySmall: headingStyle(base.displaySmall, 36),
    headlineMedium: headingStyle(base.headlineMedium, 30),
    headlineSmall: headingStyle(base.headlineSmall, 26),
    titleLarge: headingStyle(base.titleLarge, 20),
    titleMedium: base.titleMedium?.copyWith(fontWeight: FontWeight.w700),
    bodyMedium: base.bodyMedium?.copyWith(fontSize: 15),
  );

  const pill = StadiumBorder();
  const buttonSize = Size(64, 52);

  return ThemeData(
    useMaterial3: true,
    colorScheme: colorScheme,
    fontFamily: config.fonts.body,
    textTheme: textTheme,
    scaffoldBackgroundColor: colors.cream,
    appBarTheme: AppBarTheme(
      backgroundColor: colors.cream,
      foregroundColor: colors.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: textTheme.titleLarge,
    ),
    // Main actions: dark pill, as "Show my code" in the mockup.
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: colors.ink,
        foregroundColor: colors.cream,
        minimumSize: buttonSize,
        shape: pill,
        textStyle: textTheme.titleMedium,
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: colors.accent,
        foregroundColor: colors.cream,
        elevation: 0,
        minimumSize: buttonSize,
        shape: pill,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: colors.ink,
        minimumSize: buttonSize,
        shape: pill,
        side: BorderSide(color: colors.ink.withValues(alpha: 0.25)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: colors.ink),
    ),
    cardTheme: CardThemeData(
      color: colors.warmGrey,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.card),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.warmGrey,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: colors.accent, width: 2),
      ),
    ),
    dividerTheme: DividerThemeData(
      color: colors.ink.withValues(alpha: 0.1),
      thickness: 1,
      space: 1,
    ),
    extensions: [colors],
  );
}

/// `context.appColors.accent` instead of
/// `Theme.of(context).extension<AppColors>()!.accent`.
extension AppColorsContext on BuildContext {
  AppColors get appColors => Theme.of(this).extension<AppColors>()!;
}
