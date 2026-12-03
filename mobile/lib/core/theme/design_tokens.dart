import 'package:flutter/material.dart';

/// BlablaX premium design tokens (v0.2).
///
/// Identity: deep violet/indigo + teal gradient on near-black / porcelain
/// surfaces. Deliberately NOT WhatsApp green or Telegram blue.
/// Every screen reads these tokens — no hard-coded hex in widgets.
class BlablaXColors {
  // Brand — violet/indigo core, teal AI/live accent.
  static const Color violet = Color(0xFF6D5DF6);
  static const Color violetDeep = Color(0xFF4F3DF0);
  static const Color indigo = Color(0xFF5B4DFF);
  static const Color indigoDeep = Color(0xFF3D2FD6);
  static const Color teal = Color(0xFF14C8B8);
  static const Color tealDeep = Color(0xFF0AA79A);
  static const Color pink = Color(0xFFF26DB5);

  // Back-compat aliases used by the original theme.
  static const Color primary = indigo;
  static const Color primaryDark = indigoDeep;
  static const Color primaryLight = Color(0xFF8B80FF);
  static const Color secondary = violet;
  static const Color accent = Color(0xFFB388FF);

  /// Signature brand gradient — violet -> indigo -> teal, 135 degrees.
  /// Used for: FAB, send button, own bubbles, avatars, brand moments.
  /// Never for body text or full-screen backgrounds.
  static const LinearGradient brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[violet, indigo, teal],
    stops: <double>[0.0, 0.55, 1.0],
  );

  /// Softer gradient for avatars / story rings.
  static const LinearGradient ringGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[pink, violet, teal],
  );

  /// Warm gradient for destructive / end-call actions.
  static const LinearGradient dangerGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[Color(0xFFFF6B6B), Color(0xFFE5484D)],
  );

  // Light theme — porcelain, not flat white.
  static const Color backgroundLight = Color(0xFFF6F5FB);
  static const Color surfaceLight = Color(0xFFFFFFFF);
  static const Color surfaceElevatedLight = Color(0xFFFFFFFF);
  static const Color surfaceSubtleLight = Color(0xFFEEEAF9);
  static const Color textPrimaryLight = Color(0xFF17122E);
  static const Color textSecondaryLight = Color(0xFF4B4566);
  static const Color textMutedLight = Color(0xFF8A84A6);
  static const Color borderLight = Color(0xFFE6E2F2);
  static const Color onPrimary = Color(0xFFFFFFFF);
  static const Color error = Color(0xFFE5484D);
  static const Color success = Color(0xFF12B76A);

  // Dark theme — deep violet-black, not pure black.
  static const Color backgroundDark = Color(0xFF0E0B1E);
  static const Color surfaceDark = Color(0xFF1A1533);
  static const Color surfaceElevatedDark = Color(0xFF241E44);
  static const Color surfaceSubtleDark = Color(0xFF2A2350);
  static const Color textPrimaryDark = Color(0xFFF4F2FF);
  static const Color textSecondaryDark = Color(0xFFC6C0E6);
  static const Color textMutedDark = Color(0xFF8B84B0);
  static const Color borderDark = Color(0xFF2E2752);

  /// Chat background in dark mode (item 44 reference): a touch
  /// lighter than the app scaffold — dark violet-black, not pure black.
  static const Color chatBackgroundDark = Color(0xFF12101F);

  // Chat bubbles.
  static const Color outgoingBubbleLight = Color(0xFFE4E0FF);
  static const Color outgoingBubbleDark = Color(0xFF3A2FA8);
  static const Color incomingBubbleLight = Color(0xFFFFFFFF);
  static const Color incomingBubbleDark = Color(0xFF2A2638);
  static const Color aiBubbleLight = Color(0xFFE2F8F5);
  static const Color aiBubbleDark = Color(0xFF123A35);

  /// Chat outgoing gradient (item 44 reference): violet -> indigo,
  /// top to bottom — no teal. The reference's outgoing bubble is a
  /// violet-indigo gradient; the brand gradient's teal end would read
  /// as a different colour at the bubble's tail.
  static const LinearGradient chatOutgoingGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: <Color>[
      Color(0xFF8F7FFF),
      Color(0xFF6D5DF6),
      Color(0xFF4B3EE0),
    ],
    stops: <double>[0.0, 0.55, 1.0],
  );

  /// Voice-note bubbles: a FIXED teal identity by message type, never
  /// time-based (Council proposal 2). Own voice notes use this gradient;
  /// incoming voice notes use the teal-tinted surface below.
  static const LinearGradient voiceGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[teal, tealDeep],
  );
  static const Color voiceBubbleLight = Color(0xFFDFF7F3);
  static const Color voiceBubbleDark = Color(0xFF173F3A);

  /// Fixed bubble fill by message type (Council proposal 2 — colours are
  /// fixed by TYPE, never by time of day). Own text bubbles use the
  /// violet-indigo chat gradient (item 44 reference); voice notes use
  /// the fixed teal gradient, incoming bubbles use a fixed surface.
  /// Returns the gradient for gradient fills, or a solid colour;
  /// exactly one of the two is set.
  static ({LinearGradient? gradient, Color? color}) bubbleFillFor({
    required bool isMine,
    required bool isVoice,
    required bool isDark,
  }) {
    if (isVoice) {
      return (
        gradient: isMine ? voiceGradient : null,
        color: isMine
            ? null
            : (isDark ? voiceBubbleDark : voiceBubbleLight),
      );
    }
    return (
      gradient: isMine ? chatOutgoingGradient : null,
      color: isMine
          ? null
          : (isDark ? incomingBubbleDark : incomingBubbleLight),
    );
  }

  // Presence — glowing online dot.
  static const Color online = Color(0xFF22C55E);
  static const Color onlineGlow = Color(0x6622C55E);
  static const Color readReceipt = teal;

  // Starred messages — warm gold star on violet/indigo surfaces.
  static const Color starGold = Color(0xFFF5B301);
}

/// Spacing — 4pt grid, generous premium rhythm.
class BlablaXSpace {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;
  static const double section = 24;
  static const double screenPadding = 20;
}

/// Radii — soft, rounded, premium. Cards 20–28, pills for inputs.
class BlablaXRadius {
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double card = 20;
  static const double sheet = 28;
  static const double bubble = 22;
  static const double pill = 999;

  /// Composer (message input) corner radius. Deliberately FIXED, not a
  /// stadium: with `pill` (999) the radius grows with the height, so a
  /// tall multi-line composer has huge end-curves and the rectangular
  /// text block inside sits at a different distance from the edge at
  /// every corner. At 28 the single-line composer (~52 px tall) still
  /// reads as a pill, and a grown composer keeps uniform corners.
  static const double composer = 28;

  static BorderRadius get cardRadius => BorderRadius.circular(card);
  static BorderRadius get composerRadius =>
      BorderRadius.circular(composer);
  static BorderRadius get sheetRadius =>
      const BorderRadius.vertical(top: Radius.circular(sheet));
  static BorderRadius get pillRadius => BorderRadius.circular(pill);

  /// Chat bubble with the tail corner flattened on the sender's side.
  /// Directional so it mirrors correctly in Arabic RTL.
  static BorderRadiusDirectional bubbleRadius({required bool isMine}) =>
      BorderRadiusDirectional.only(
        topStart: const Radius.circular(bubble),
        topEnd: const Radius.circular(bubble),
        bottomStart: Radius.circular(isMine ? bubble : 6),
        bottomEnd: Radius.circular(isMine ? 6 : bubble),
      );
}

/// Soft shadows — layered, low-opacity, never harsh.
class BlablaXShadows {
  static List<BoxShadow> card({required bool isDark}) => <BoxShadow>[
        BoxShadow(
          color: isDark
              ? Colors.black.withOpacity(0.45)
              : const Color(0xFF17122E).withOpacity(0.08),
          blurRadius: 16,
          offset: const Offset(0, 4),
        ),
        BoxShadow(
          color: isDark
              ? Colors.black.withOpacity(0.25)
              : const Color(0xFF17122E).withOpacity(0.04),
          blurRadius: 32,
          offset: const Offset(0, 12),
        ),
      ];

  static List<BoxShadow> floating({required bool isDark}) => <BoxShadow>[
        BoxShadow(
          color: isDark
              ? Colors.black.withOpacity(0.55)
              : const Color(0xFF4F3DF0).withOpacity(0.28),
          blurRadius: 24,
          offset: const Offset(0, 8),
        ),
      ];

  static List<BoxShadow> glowTeal() => <BoxShadow>[
        const BoxShadow(
          color: Color(0x6614C8B8),
          blurRadius: 12,
          spreadRadius: 2,
        ),
      ];
}

/// Typography scale — one scale, script-aware line heights.
/// Arabic (RTL) needs looser leading than Latin: body 1.75 vs 1.53.
/// Implementers: use [BlablaXTypography.styleFor] so Arabic text gets the
/// roomier leading automatically; never hard-code a single line height.
class BlablaXTypography {
  // Font family names. Cairo is the primary Arabic face (bundled in
  // pubspec.yaml from assets/fonts/Cairo.ttf, OFL); Tajawal is the
  // fallback. Latin text falls back to Inter, then the system font.
  // The theme applies fontFamily 'Cairo' + fontFamilyFallback so a
  // missing file degrades gracefully instead of silently switching faces.
  static const String latinFamily = 'Inter';
  static const String arabicFamily = 'Cairo';
  static const List<String> fontFamilyFallback = <String>[
    'Tajawal',
    'IBM Plex Sans Arabic',
    'Inter',
  ];

  static const double display = 32;
  static const double headline = 24;
  static const double title = 20;
  static const double titleSmall = 17;
  static const double bodyLarge = 17;
  static const double body = 16;
  static const double bodySmall = 15;
  static const double label = 15;
  static const double caption = 13;
  static const double overline = 11;

  static double lineHeight({required bool isArabic, required double size}) {
    if (isArabic) return size >= 20 ? 1.5 : 1.75;
    return size >= 20 ? 1.3 : 1.5;
  }

  static TextStyle styleFor({
    required BuildContext context,
    required double size,
    FontWeight weight = FontWeight.w400,
    Color? color,
  }) {
    final bool isArabic =
        Localizations.localeOf(context).languageCode == 'ar';
    return TextStyle(
      fontSize: size,
      fontWeight: weight,
      height: lineHeight(isArabic: isArabic, size: size),
      color: color,
    );
  }
}

/// Motion — quick, springy, functional. No decoration for its own sake.
class BlablaXMotion {
  static const Duration fast = Duration(milliseconds: 120);
  static const Duration base = Duration(milliseconds: 220);
  static const Duration medium = Duration(milliseconds: 320);
  static const Duration slow = Duration(milliseconds: 450);
  static const Curve standard = Curves.easeOutCubic;
  static const Curve emphasized = Curves.easeInOutCubic;
}
