import 'package:flutter/material.dart';
import 'package:blablax/core/theme/design_tokens.dart';

/// The bundled BlablaX logo (rebrand 2026-12-09 12:18, approved
/// mockup v4 — Ibrahim): the blue letter B with a white dolphin
/// forming it. Two variants from the SAME mask
/// (`branding/prepare_b_logo_assets.py` builds both from his upload,
/// flat colours, no keying noise):
/// * blue B, transparent dolphin hole + counters — light surfaces.
/// * white B, transparent dolphin hole + counters — dark / deep-blue
///   surfaces; the dolphin shows the background colour through the
///   hole, so it can never be a different shade.
/// The old abstract swoosh is retired.
///
/// The logo itself stays — it IS the brand. What is gone (fix round
/// 2026-12-09, item 4 — Ibrahim: remove the dolphin button AND its
/// animation/movement from the entire app): the composer's dolphin
/// quick-reaction button, the full-screen swimming overlay, the
/// swimming loading indicator and the swim trigger. Old dolphin
/// messages still render (a static chip, below) and the backend
/// `dolphin` message type is untouched; they just never move again.
const String kDolphinLogoAsset =
    'assets/images/blablax-logo-b-dolphin.png';
const String kDolphinLogoWhiteAsset =
    'assets/images/blablax-logo-b-dolphin-white.png';

/// Which logo variant to draw. [auto] (the default) follows the
/// theme brightness: blue B on light surfaces, white B on dark ones.
/// [light] / [dark] pin one variant — splash + login are deep blue
/// in both themes, so they pin [dark].
enum BlablaXLogoVariant { auto, light, dark }

/// The BlablaX logo, with a graceful fallback if the asset ever fails
/// to load (a blue circle with a chat mark — never a blank hole).
class DolphinLogo extends StatelessWidget {
  const DolphinLogo({
    required this.size,
    this.variant = BlablaXLogoVariant.auto,
    super.key,
  });

  final double size;
  final BlablaXLogoVariant variant;

  String _asset(BuildContext context) {
    switch (variant) {
      case BlablaXLogoVariant.light:
        return kDolphinLogoAsset;
      case BlablaXLogoVariant.dark:
        return kDolphinLogoWhiteAsset;
      case BlablaXLogoVariant.auto:
        return Theme.of(context).brightness == Brightness.dark
            ? kDolphinLogoWhiteAsset
            : kDolphinLogoAsset;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      _asset(context),
      width: size,
      height: size,
      fit: BoxFit.contain,
      semanticLabel: 'BlablaX',
      errorBuilder:
          (BuildContext context, Object error, StackTrace? stackTrace) {
        return Container(
          width: size,
          height: size,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: BlablaXColors.chatOutgoingGradient,
          ),
          child: Icon(
            Icons.chat_bubble_rounded,
            color: Colors.white,
            size: size * 0.5,
          ),
        );
      },
    );
  }
}

/// The dolphin message's history entry (item 62 — the dolphin is
/// animation-only no longer: fix round 2026-12-09, item 4, removed
/// the swim, so this is now a STATIC pill — a tiny blue dolphin
/// glyph + "Dolphin" / "دولفين" text, no tap affordance, no replay).
/// Old dolphin messages still render this way; new ones cannot be
/// sent from the app any more (the composer button is gone).
class DolphinMessageChip extends StatelessWidget {
  const DolphinMessageChip({super.key});

  @override
  Widget build(BuildContext context) {
    final bool isArabic =
        Localizations.localeOf(context).languageCode == 'ar';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: BlablaXColors.blue.withOpacity(0.12),
        borderRadius: BorderRadius.circular(BlablaXRadius.pill),
        border: Border.all(
          color: BlablaXColors.blue.withOpacity(0.35),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const DolphinLogo(size: 18),
          const SizedBox(width: 6),
          Text(
            isArabic ? 'دولفين' : 'Dolphin',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: BlablaXColors.blue,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ),
    );
  }
}

/// The composer's send button (item 44 reference, restyled in the
/// polish round — item 52: the old bubble-mark shape, three rounded
/// corners and one sharp "tail" corner, read as inconsistent next to
/// the pill composer). It is a CIRCLE: 44 px, blue gradient, floating
/// shadow, white send arrow. Fix round 2026-12-09, item 4: the send
/// button is now ALWAYS shown (the dolphin quick-reaction button
/// beside it is gone), so it is the composer's only action button.
class BubbleMarkButton extends StatelessWidget {
  const BubbleMarkButton({
    required this.onPressed,
    required this.tooltip,
    this.size = 44,
    super.key,
  });

  final VoidCallback onPressed;
  final String tooltip;
  final double size;

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: BlablaXColors.chatOutgoingGradient,
        boxShadow: BlablaXShadows.floating(isDark: isDark),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: Tooltip(
            message: tooltip,
            child: Icon(
              Icons.send_rounded,
              color: Colors.white,
              size: size * 0.45,
            ),
          ),
        ),
      ),
    );
  }
}

/// Dolphin empty state: the logo above a title and an optional hint
/// (stretch — replaces the plain "no chats" / "no messages yet" text).
/// Static on purpose: the logo never animates here, so any screen
/// showing it can still settle in widget tests.
class DolphinEmptyState extends StatelessWidget {
  const DolphinEmptyState({
    required this.title,
    this.subtitle,
    this.logoSize = 120,
    super.key,
  });

  final String title;
  final String? subtitle;
  final double logoSize;

  @override
  Widget build(BuildContext context) {
    // Scrollable (not a bare Column): when the emoji picker is open
    // the chat area shrinks and the logo + title + hint no longer
    // fit — a bare Column overflowed (yellow/black stripes on a real
    // phone, a test failure in widget tests). The scroll view lets
    // the empty state shrink into whatever space is left.
    return Center(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(BlablaXSpace.xxxl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              DolphinLogo(size: logoSize),
              const SizedBox(height: BlablaXSpace.lg),
              Text(
                title,
                style: Theme.of(context).textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              if (subtitle != null) ...<Widget>[
                const SizedBox(height: BlablaXSpace.sm),
                Text(
                  subtitle!,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                  textAlign: TextAlign.center,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
