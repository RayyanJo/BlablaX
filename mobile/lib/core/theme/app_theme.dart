import 'package:flutter/material.dart';

import 'design_tokens.dart';

/// BlablaX premium theme (v0.3 — BLUE rebrand 2026-12-03) — vivid
/// royal blue (Muse-logo blue #2B7FFF) on a clean light base and dark
/// blue-black surfaces. Supersedes the violet/lavender theme (v0.2).
///
/// All values come from [BlablaXColors] / [BlablaXRadius] / [BlablaXSpace] tokens (see
/// design_tokens.dart); widgets must not hard-code colours, radii, or
/// spacing.
class AppTheme {
  static TextTheme _textTheme(Color textColor, Color mutedColor) {
    TextStyle style(
      double size,
      FontWeight weight,
      double height,
    ) =>
        TextStyle(
          fontSize: size,
          fontWeight: weight,
          height: height,
          color: textColor,
          // Polish round (item 59): the font was too big and the
          // words too spread out. One step smaller across the scale,
          // tighter leading, and slightly tighter word spacing.
          // (No letterSpacing: it breaks Arabic letter-joining.)
          wordSpacing: -0.5,
        );
    return TextTheme(
      displayLarge: style(30, FontWeight.w700, 1.2),
      displayMedium: style(26, FontWeight.w700, 1.25),
      headlineLarge: style(22, FontWeight.w700, 1.3),
      headlineMedium: style(19, FontWeight.w700, 1.35),
      headlineSmall: style(17, FontWeight.w600, 1.4),
      titleLarge: style(19, FontWeight.w600, 1.35),
      titleMedium: style(16, FontWeight.w600, 1.4),
      titleSmall: style(14, FontWeight.w600, 1.45),
      bodyLarge: style(16, FontWeight.w400, 1.5),
      bodyMedium: style(15, FontWeight.w400, 1.5),
      bodySmall: style(14, FontWeight.w400, 1.45),
      labelLarge: style(14, FontWeight.w600, 1.3),
      labelMedium: style(13, FontWeight.w600, 1.35),
      labelSmall: style(12, FontWeight.w600, 1.35),
    ).apply(bodyColor: textColor, displayColor: textColor);
  }

  static ThemeData _build({required bool isDark}) {
    final Color background =
        isDark ? BlablaXColors.backgroundDark : BlablaXColors.backgroundLight;
    final Color surface =
        isDark ? BlablaXColors.surfaceDark : BlablaXColors.surfaceLight;
    final Color surfaceElevated = isDark
        ? BlablaXColors.surfaceElevatedDark
        : BlablaXColors.surfaceElevatedLight;
    final Color subtle = isDark
        ? BlablaXColors.surfaceSubtleDark
        : BlablaXColors.surfaceSubtleLight;
    final Color textPrimary =
        isDark ? BlablaXColors.textPrimaryDark : BlablaXColors.textPrimaryLight;
    final Color textSecondary = isDark
        ? BlablaXColors.textSecondaryDark
        : BlablaXColors.textSecondaryLight;
    final Color textMuted =
        isDark ? BlablaXColors.textMutedDark : BlablaXColors.textMutedLight;
    final Color border =
        isDark ? BlablaXColors.borderDark : BlablaXColors.borderLight;
    final Color primary =
        isDark ? BlablaXColors.primaryLight : BlablaXColors.blue;

    final ColorScheme colorScheme = ColorScheme(
      brightness: isDark ? Brightness.dark : Brightness.light,
      primary: primary,
      onPrimary: Colors.white,
      primaryContainer: isDark
          ? BlablaXColors.outgoingBubbleDark
          : BlablaXColors.outgoingBubbleLight,
      onPrimaryContainer: textPrimary,
      secondary: BlablaXColors.teal,
      onSecondary: Colors.white,
      secondaryContainer:
          isDark ? BlablaXColors.aiBubbleDark : BlablaXColors.aiBubbleLight,
      onSecondaryContainer: textPrimary,
      tertiary: BlablaXColors.pink,
      error: BlablaXColors.error,
      onError: Colors.white,
      surface: surface,
      onSurface: textPrimary,
      surfaceContainerHighest: subtle,
      onSurfaceVariant: textSecondary,
      outline: border,
      outlineVariant: border,
      shadow: isDark ? Colors.black : const Color(0xFF0F1B2D),
      scrim: Colors.black54,
      inverseSurface: isDark ? surfaceElevated : BlablaXColors.backgroundDark,
      onInverseSurface: isDark ? textPrimary : BlablaXColors.textPrimaryDark,
      surfaceTint: primary,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: isDark ? Brightness.dark : Brightness.light,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: background,
      // Cairo (Arabic, bundled) with Tajawal / Plex / Inter fallback.
      // Every TextStyle that does not set its own family inherits this.
      fontFamily: BlablaXTypography.arabicFamily,
      fontFamilyFallback: BlablaXTypography.fontFamilyFallback,
      textTheme: _textTheme(textPrimary, textMuted),
      appBarTheme: AppBarTheme(
        backgroundColor: background.withOpacity(0.92),
        foregroundColor: textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          color: textPrimary,
        ),
        iconTheme: IconThemeData(color: textPrimary),
      ),
      cardTheme: CardTheme(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BlablaXRadius.cardRadius,
          side: BorderSide(color: border),
        ),
        margin: const EdgeInsets.symmetric(
          horizontal: BlablaXSpace.lg,
          vertical: 4,
        ),
      ),
      dialogTheme: DialogTheme(
        backgroundColor: surfaceElevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(BlablaXRadius.sheet),
        ),
        elevation: 0,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surfaceElevated,
        shape: RoundedRectangleBorder(
          borderRadius: BlablaXRadius.sheetRadius,
        ),
      ),
      dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: subtle,
        hintStyle: TextStyle(color: textMuted),
        prefixIconColor: textMuted,
        suffixIconColor: textMuted,
        border: OutlineInputBorder(
          borderRadius: BlablaXRadius.pillRadius,
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BlablaXRadius.pillRadius,
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BlablaXRadius.pillRadius,
          borderSide: BorderSide(color: primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BlablaXRadius.pillRadius,
          borderSide: const BorderSide(color: BlablaXColors.error, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: BlablaXSpace.xl,
          vertical: BlablaXSpace.md,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          // Blue rebrand: filled surfaces carrying WHITE text use
          // blueDeep (#2563EB, 5.17 vs white — WCAG AA), not the
          // primary #2B7FFF (3.76 — AA only for large text / icons).
          backgroundColor: BlablaXColors.blueDeep,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BlablaXRadius.pillRadius,
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: BlablaXSpace.xxl,
            vertical: BlablaXSpace.lg,
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: BlablaXColors.blueDeep,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BlablaXRadius.pillRadius,
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: BlablaXSpace.xxl,
            vertical: BlablaXSpace.lg,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: primary),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: BlablaXColors.blueDeep,
        foregroundColor: Colors.white,
        elevation: 6,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface.withOpacity(0.92),
        elevation: 0,
        height: 72,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        indicatorColor: primary.withOpacity(0.14),
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(BlablaXRadius.pill),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith<TextStyle?>(
          (Set<WidgetState> states) => TextStyle(
            fontSize: 12,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
          ),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: surface,
        selectedIconTheme: IconThemeData(color: primary),
        unselectedIconTheme: IconThemeData(color: textMuted),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith<Color?>(
          (Set<WidgetState> states) =>
              states.contains(WidgetState.selected) ? Colors.white : null,
        ),
        trackColor: WidgetStateProperty.resolveWith<Color?>(
          (Set<WidgetState> states) => states.contains(WidgetState.selected)
              ? BlablaXColors.blue
              : subtle,
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: subtle,
        selectedColor: primary.withOpacity(0.14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(BlablaXRadius.pill),
          side: BorderSide(color: border),
        ),
        labelStyle: TextStyle(fontSize: 13, color: textPrimary),
      ),
      listTileTheme: ListTileThemeData(
        // Polish round (item 59): tighter option spacing — list rows
        // sit closer together instead of floating 8 px apart.
        contentPadding: const EdgeInsets.symmetric(
          horizontal: BlablaXSpace.screenPadding,
          vertical: 4,
        ),
        titleTextStyle: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: textPrimary,
        ),
        subtitleTextStyle: TextStyle(fontSize: 13, color: textSecondary),
        iconColor: textSecondary,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark
            ? BlablaXColors.surfaceElevatedDark
            : BlablaXColors.textPrimaryLight,
        contentTextStyle: const TextStyle(color: Colors.white),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(BlablaXRadius.md),
        ),
        behavior: SnackBarBehavior.floating,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: primary),
    );
  }

  static ThemeData get lightTheme => _build(isDark: false);
  static ThemeData get darkTheme => _build(isDark: true);
}
