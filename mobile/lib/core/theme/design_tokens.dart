import 'package:flutter/material.dart';

/// BlablaX premium design tokens (v0.4 — B+dolphin rebrand 2026-12-09).
///
/// Identity: vivid royal blue (the blue of the MUSE logo) on a clean
/// light/white base, dark blue-black in dark mode. Rebrand decided by
/// Ibrahim 2026-12-03 21:58, confirmed 22:00 ("خلفية اللوغو ابيض
/// وايقونة التطبيق كمان" — logo background white, app icon white too).
/// SUPERSEDES the violet/indigo + lavender system (v0.2) and the
/// white-gradient logo: no violet remains in the UI.
/// Every screen reads these tokens — no hard-coded hex in widgets.
///
/// 2026-12-09 12:18 — B+dolphin identity (Ibrahim approved mockup
/// v4): the logo is now the blue letter B with a white dolphin
/// forming it (blue B on light surfaces, white B on the deep-blue
/// identity background). The old abstract swoosh is retired; the
/// deep-blue gradient below is the login/splash/icon background.
///
/// The blue system:
/// * [blue] #2B7FFF — primary, the Muse-logo blue. Brand accent,
///   icons, links, selection, toggles. White on it scores 3.76, so
///   it carries NO white body text (only icons / large text, which
///   clear the 3:1 non-text bar).
/// * [blueDeep] #2563EB, [blueDark] #1D63E8, [blueDeepest] #1E40AF —
///   filled surfaces that carry white text: white on each clears
///   WCAG AA 4.5 (5.17 / 5.25 / 8.72). The outgoing chat gradient
///   runs [blueDeep] -> [blueDark] -> [blueDeepest] for exactly
///   this reason — every stop is AA-safe under white text.
/// * [blueLight] #60A5FA — light blue for dark-mode primary and
///   light accents on dark surfaces.
class BlablaXColors {
  // Brand — vivid royal blue core, teal AI/live accent.
  static const Color blue = Color(0xFF2B7FFF);
  static const Color blueDeep = Color(0xFF2563EB);
  static const Color blueDark = Color(0xFF1D63E8);
  static const Color blueDeepest = Color(0xFF1E40AF);
  static const Color blueLight = Color(0xFF60A5FA);
  static const Color teal = Color(0xFF14C8B8);
  static const Color tealDeep = Color(0xFF0AA79A);
  static const Color pink = Color(0xFFF26DB5);

  // Back-compat aliases used by the original theme.
  static const Color primary = blue;
  static const Color primaryDark = blueDark;
  static const Color primaryLight = blueLight;
  static const Color secondary = blue;
  static const Color accent = blueLight;

  /// Signature brand gradient — royal blue, bright to deep.
  /// Used for: FAB, send button, own bubbles, avatars, brand moments.
  /// Never for body text or full-screen backgrounds.
  static const LinearGradient brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[blue, blueDeep, blueDark],
    stops: <double>[0.0, 0.55, 1.0],
  );

  /// The B's own blue (median interior #1365D7, sampled from
  /// Ibrahim's upload) — the flat colour of the new B logo on light
  /// surfaces. The white variant is used on the deep background.
  static const Color logoBlue = Color(0xFF1365D7);

  /// Deep-blue identity gradient (rebrand 2026-12-09 12:18, approved
  /// mockup v4, sampled bands): the login/splash background AND the
  /// launcher-icon background share these EXACT stops — top #082061,
  /// mid #0D2C74, bottom #0A2566, vertical. One definition, three
  /// surfaces, zero shade drift (see mobile/tools/
  /// generate_launcher_icon.py and
  /// @drawable/splash_background_gradient).
  static const Color brandDeepTop = Color(0xFF082061);
  static const Color brandDeepMid = Color(0xFF0D2C74);
  static const Color brandDeepBottom = Color(0xFF0A2566);

  static const LinearGradient brandDeepGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: <Color>[brandDeepTop, brandDeepMid, brandDeepBottom],
    stops: <double>[0.0, 0.5, 1.0],
  );

  /// Wave strokes on the deep background: white, clearly visible on
  /// the gradient (fix round 2026-12-09, item 3 — 15% was invisible
  /// on the login background, Ibrahim saw a plain dark surface).
  /// 30% reads as waves without competing with the logo.
  static const Color brandWave = Color(0x4DFFFFFF);

  /// Softer gradient for avatars / story rings.
  static const LinearGradient ringGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[pink, blue, teal],
  );

  /// Warm gradient for destructive / end-call actions.
  static const LinearGradient dangerGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[Color(0xFFFF6B6B), Color(0xFFE5484D)],
  );

  // Light theme — clean white base with a whisper of blue, not flat
  // white and not lavender.
  static const Color backgroundLight = Color(0xFFF8FAFF);
  static const Color surfaceLight = Color(0xFFFFFFFF);
  static const Color surfaceElevatedLight = Color(0xFFFFFFFF);
  static const Color surfaceSubtleLight = Color(0xFFEAF1FF);
  static const Color textPrimaryLight = Color(0xFF0F1B2D);
  static const Color textSecondaryLight = Color(0xFF33415C);
  static const Color textMutedLight = Color(0xFF64748B);
  static const Color borderLight = Color(0xFFDCE6F5);
  static const Color onPrimary = Color(0xFFFFFFFF);
  static const Color error = Color(0xFFE5484D);
  static const Color success = Color(0xFF12B76A);

  // Dark theme — dark blue-black, not pure black, not violet-black.
  static const Color backgroundDark = Color(0xFF0A1628);
  static const Color surfaceDark = Color(0xFF12233D);
  static const Color surfaceElevatedDark = Color(0xFF1A2F4D);
  static const Color surfaceSubtleDark = Color(0xFF1E3556);
  static const Color textPrimaryDark = Color(0xFFF2F7FF);
  static const Color textSecondaryDark = Color(0xFFC3D2E8);
  static const Color textMutedDark = Color(0xFF8AA0BF);
  static const Color borderDark = Color(0xFF24395C);

  /// Chat background in dark mode (item 44 reference): a touch
  /// lighter than the app scaffold — dark blue-black, not pure black.
  static const Color chatBackgroundDark = Color(0xFF0D1B30);

  // Chat bubbles.
  static const Color outgoingBubbleLight = Color(0xFFDCEBFF);
  static const Color outgoingBubbleDark = Color(0xFF1E40AF);
  static const Color incomingBubbleLight = Color(0xFFFFFFFF);
  static const Color incomingBubbleDark = Color(0xFF1C2E4A);

  /// Blue rebrand (2026-12-03): incoming bubbles are WHITE on the
  /// clean light-blue-white background; the AI assistant bubble is
  /// white too, with its teal border (see ai_chat_screen) as the AI
  /// marker.
  static const Color aiBubbleLight = Color(0xFFFFFFFF);
  static const Color aiBubbleDark = Color(0xFF123A35);

  /// Chat outgoing gradient (item 44 reference, rebranded blue):
  /// royal blue -> deep blue -> deepest blue, top to bottom.
  /// Every stop clears WCAG AA against white text (5.17 / 5.25 /
  /// 8.72), so the white message text is AA-safe across the whole
  /// bubble — the old gradient's bright top stop did not.
  static const LinearGradient chatOutgoingGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: <Color>[
      Color(0xFF2563EB),
      Color(0xFF1D63E8),
      Color(0xFF1E40AF),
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
  /// blue chat gradient (item 44 reference, rebranded); voice notes use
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
        color: isMine ? null : (isDark ? voiceBubbleDark : voiceBubbleLight),
      );
    }
    return (
      gradient: isMine ? chatOutgoingGradient : null,
      color:
          isMine ? null : (isDark ? incomingBubbleDark : incomingBubbleLight),
    );
  }

  // Presence — glowing online dot.
  static const Color online = Color(0xFF22C55E);
  static const Color onlineGlow = Color(0x6622C55E);
  static const Color readReceipt = teal;

  // Starred messages — warm gold star on blue surfaces.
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
  static BorderRadius get composerRadius => BorderRadius.circular(composer);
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
              : const Color(0xFF0F1B2D).withOpacity(0.08),
          blurRadius: 16,
          offset: const Offset(0, 4),
        ),
        BoxShadow(
          color: isDark
              ? Colors.black.withOpacity(0.25)
              : const Color(0xFF0F1B2D).withOpacity(0.04),
          blurRadius: 32,
          offset: const Offset(0, 12),
        ),
      ];

  static List<BoxShadow> floating({required bool isDark}) => <BoxShadow>[
        BoxShadow(
          color: isDark
              ? Colors.black.withOpacity(0.55)
              : const Color(0xFF2563EB).withOpacity(0.28),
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

  static const double display = 30;
  static const double headline = 22;
  static const double title = 19;
  static const double titleSmall = 16;
  static const double bodyLarge = 16;
  static const double body = 15;
  static const double bodySmall = 14;
  static const double label = 14;
  static const double caption = 12;
  static const double overline = 10;

  static double lineHeight({required bool isArabic, required double size}) {
    // Polish round (item 59): tighter leading than before — the old
    // Arabic body leading (1.75) and Latin (1.5) read as spread-out
    // and oversized next to the premium compact design.
    if (isArabic) return size >= 20 ? 1.4 : 1.6;
    return size >= 20 ? 1.25 : 1.45;
  }

  static TextStyle styleFor({
    required BuildContext context,
    required double size,
    FontWeight weight = FontWeight.w400,
    Color? color,
  }) {
    final bool isArabic = Localizations.localeOf(context).languageCode == 'ar';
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
