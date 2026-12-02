import 'package:flutter/material.dart';

import 'design_tokens.dart';

/// BlablaX premium theme (v0.2) — deep violet/teal gradient identity on
/// porcelain light and violet-black dark surfaces.
///
/// Deliberately NOT WhatsApp green or Telegram blue. All values come from
/// [BlablaXColors] / [BlablaXRadius] / [BlablaXSpace] tokens (see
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
        );
    return TextTheme(
      displayLarge: style(32, FontWeight.w700, 1.25),
      displayMedium: style(28, FontWeight.w700, 1.3),
      headlineLarge: style(24, FontWeight.w700, 1.33),
      headlineMedium: style(20, FontWeight.w700, 1.4),
      headlineSmall: style(18, FontWeight.w600, 1.44),
      titleLarge: style(20, FontWeight.w600, 1.4),
      titleMedium: style(17, FontWeight.w600, 1.45),
      titleSmall: style(15, FontWeight.w600, 1.5),
      bodyLarge: style(17, FontWeight.w400, 1.55),
      bodyMedium: style(16, FontWeight.w400, 1.55),
      bodySmall: style(15, FontWeight.w400, 1.5),
      labelLarge: style(15, FontWeight.w600, 1.35),
      labelMedium: style(14, FontWeight.w600, 1.4),
      labelSmall: style(13, FontWeight.w600, 1.4),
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
    final Color textPrimary = isDark
        ? BlablaXColors.textPrimaryDark
        : BlablaXColors.textPrimaryLight;
    final Color textSecondary = isDark
        ? BlablaXColors.textSecondaryDark
        : BlablaXColors.textSecondaryLight;
    final Color textMuted =
        isDark ? BlablaXColors.textMutedDark : BlablaXColors.textMutedLight;
    final Color border =
        isDark ? BlablaXColors.borderDark : BlablaXColors.borderLight;
    final Color primary =
        isDark ? BlablaXColors.primaryLight : BlablaXColors.violet;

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
      secondaryContainer: isDark
          ? BlablaXColors.aiBubbleDark
          : BlablaXColors.aiBubbleLight,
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
      shadow: isDark ? Colors.black : const Color(0xFF17122E),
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
          fontSize: 20,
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
          vertical: BlablaXSpace.sm,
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
          backgroundColor: BlablaXColors.violet,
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
          backgroundColor: BlablaXColors.violet,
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
        backgroundColor: BlablaXColors.violet,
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
          (Set<WidgetState> states) => states.contains(WidgetState.selected)
              ? Colors.white
              : null,
        ),
        trackColor: WidgetStateProperty.resolveWith<Color?>(
          (Set<WidgetState> states) => states.contains(WidgetState.selected)
              ? BlablaXColors.violet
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
        contentPadding: const EdgeInsets.symmetric(
          horizontal: BlablaXSpace.screenPadding,
          vertical: BlablaXSpace.sm,
        ),
        titleTextStyle: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: textPrimary,
        ),
        subtitleTextStyle: TextStyle(fontSize: 14, color: textSecondary),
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
