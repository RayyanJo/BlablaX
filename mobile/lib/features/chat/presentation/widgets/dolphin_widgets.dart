import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:blablax/core/theme/design_tokens.dart';

import '../../data/models/message.dart';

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
/// ANIMATION-ONLY: Ibrahim does not want it to sit in the list like a
/// sticker at all, only the movement). No static image: a small
/// system-style pill — a tiny blue dolphin glyph + "Dolphin" /
/// "دولفين" text. Tapping it replays the full-screen swim via [onTap]
/// (wired by the chat screen); a null [onTap] still renders the pill
/// without a tap affordance. The swim itself lives in
/// [SwimmingDolphinOverlay].
class DolphinMessageChip extends StatelessWidget {
  const DolphinMessageChip({required this.onTap, super.key});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bool isArabic =
        Localizations.localeOf(context).languageCode == 'ar';
    return Semantics(
      button: true,
      label: isArabic
          ? 'دولفين — اضغط لإعادة الحركة'
          : 'Dolphin — tap to replay',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(BlablaXRadius.pill),
        child: Container(
          padding:
              const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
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
        ),
      ),
    );
  }
}

/// Decides whether a newly arrived list of messages should play the
/// full-screen swim (item 53). Pure logic, so widget tests can cover
/// the trigger without pumping a whole chat screen:
///
/// * the FIRST list a chat loads only seeds the seen ids — opening a
///   chat full of old dolphins must not swim;
/// * only the NEWEST message can trigger, and only once it is
///   server-confirmed (not `sending`, not `failed`): the optimistic
///   insert and the server confirmation carry different ids for the
///   same message, so triggering on the optimistic one would swim
///   twice for one send. Pagination only prepends older messages, so
///   it can never make the newest message a new dolphin.
class DolphinSwimTrigger {
  final Set<String> _seenDolphinIds = <String>{};

  bool shouldSwim({
    required List<Message>? previous,
    required List<Message> current,
  }) {
    bool trigger = false;
    if (current.isNotEmpty) {
      final Message last = current.last;
      trigger = previous != null &&
          last.type == MessageType.dolphin &&
          last.status != MessageStatus.sending &&
          last.status != MessageStatus.failed &&
          !_seenDolphinIds.contains(last.id);
    }
    _seenDolphinIds.addAll(
      current
          .where((Message m) => m.type == MessageType.dolphin)
          .map((Message m) => m.id),
    );
    return trigger;
  }
}

/// A REAL swimming dolphin (item 53 — Ibrahim rejected the old
/// in-place rise+settle: "either cancel the idea or give me something
/// actually alive"). Our own B logo, drawn LARGE, swims ACROSS
/// the whole chat screen from right to left (Arabic reading direction)
/// along a gentle sine-wave path, its nose following the slope of the
/// path, with a small bubble trail behind it. About 1.8 s, once, then
/// it calls [onDone] (the caller removes the overlay) and stops —
/// never looping, so widget tests can still settle.
///
/// The logo as drawn faces right (snout at the right); swimming
/// right-to-left it is flipped horizontally so the snout leads.
class SwimmingDolphinOverlay extends StatefulWidget {
  const SwimmingDolphinOverlay({
    required this.onDone,
    this.size = 170,
    super.key,
  });

  /// Called exactly once, when the swim finishes. The caller removes
  /// this overlay then; the overlay never removes itself.
  final VoidCallback onDone;

  /// Logo size in logical pixels (clamped to 45% of the screen width
  /// on narrow phones).
  final double size;

  static const Duration swimDuration = Duration(milliseconds: 1800);

  /// Sine-wave path: [p] is 0 (off-screen right) to 1 (off-screen
  /// left). The wave makes 1.5 undulations across the screen.
  static Offset pathPoint(
    double p,
    double width,
    double height,
    double size,
  ) {
    final double x = width + size - p * (width + 2 * size);
    final double midY = height * 0.42;
    final double amplitude = math.min(56, height * 0.12);
    final double y = midY + math.sin(p * 2 * math.pi * 1.5) * amplitude;
    return Offset(x, y);
  }

  @override
  State<SwimmingDolphinOverlay> createState() => _SwimmingDolphinOverlayState();
}

class _SwimmingDolphinOverlayState extends State<SwimmingDolphinOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: SwimmingDolphinOverlay.swimDuration,
      vsync: this,
    )..addStatusListener((AnimationStatus status) {
        if (status == AnimationStatus.completed) widget.onDone();
      });
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Taps pass through: the swim is decoration over the chat, never
    // a blocker (a dolphin arriving mid-scroll must not eat taps).
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final double width = constraints.maxWidth;
          final double height = constraints.maxHeight;
          final double size = math.min(widget.size, width * 0.45);
          return AnimatedBuilder(
            animation: _controller,
            builder: (BuildContext context, Widget? child) {
              final double p = _controller.value;
              final Offset pos =
                  SwimmingDolphinOverlay.pathPoint(p, width, height, size);
              // Nose follows the path's slope: the derivative of the
              // sine wave over the horizontal speed. The logo is
              // flipped (it faces right, it swims left), so the tilt
              // is measured against the leftward heading.
              final double amplitude = math.min(56, height * 0.12);
              final double dyDp = amplitude *
                  2 *
                  math.pi *
                  1.5 *
                  math.cos(p * 2 * math.pi * 1.5);
              final double tilt = math.atan2(-dyDp, width + 2 * size);
              // Fade in at the right edge, fade out at the left edge.
              final double fade =
                  p < 0.08 ? p / 0.08 : (p > 0.92 ? (1 - p) / 0.08 : 1);
              return Stack(
                children: <Widget>[
                  // Bubble trail: a few small circles behind the
                  // dolphin (to its right — it swims left), each
                  // sitting on the path a little earlier, shrinking
                  // and fading with distance.
                  for (int i = 0; i < 5; i++)
                    Builder(
                      builder: (BuildContext context) {
                        final double pt = p - 0.035 * (i + 1);
                        if (pt < 0) return const SizedBox.shrink();                        final Offset trailPos =
                            SwimmingDolphinOverlay.pathPoint(
                          pt,
                          width,
                          height,
                          size,
                        );
                        final double radius = 8 - i * 1.4;
                        return Positioned(
                          left: trailPos.dx + size * 0.62 + i * 12 - radius,
                          top: trailPos.dy - size * 0.05 - radius,
                          child: Opacity(
                            opacity: (0.55 - i * 0.1) * fade,
                            child: Container(
                              width: radius * 2,
                              height: radius * 2,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white.withOpacity(0.65),
                                // Item 62: the trail rings are the
                                // approved BLUE, not teal — teal was the
                                // off-brand colour in the swim (the
                                // dolphin itself is the approved B logo
                                // asset, branding/blablax-logo-b-dolphin.png).
                                border: Border.all(
                                  color: BlablaXColors.blue.withOpacity(0.7),
                                  width: 1,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  Positioned(
                    left: pos.dx - size * 0.75,
                    top: pos.dy - size * 0.75,
                    child: Opacity(
                      opacity: fade,
                      child: SizedBox(
                        width: size * 1.5,
                        height: size * 1.5,
                        child: Stack(
                          alignment: Alignment.center,
                          children: <Widget>[
                            // Soft blue water-glow behind the dolphin:
                            // it keeps the logo readable on ANY chat
                            // background — clean light or dark blue-black
                            // (blue rebrand 2026-12-03 21:58).
                            Container(
                              width: size * 1.5,
                              height: size * 1.5,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: RadialGradient(
                                  colors: <Color>[
                                    BlablaXColors.blue.withOpacity(0.28),
                                    BlablaXColors.blue.withOpacity(0.0),
                                  ],
                                ),
                              ),
                            ),
                            Transform.rotate(
                              angle: tilt,
                              child: Transform.flip(
                                flipX: true,
                                // Rebrand 2026-12-09: the swim crosses
                                // the clean light chat background in
                                // light mode and dark blue-black in dark
                                // mode — DolphinLogo picks its variant
                                // by brightness (blue B / white B), so
                                // it stays legible on both.
                                child: DolphinLogo(size: size),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

/// The composer's dolphin quick-reaction button (item 42, Messenger
/// Like-button style): shown when the text field is empty, replacing
/// Send. A pale blue disc with the B logo inside — the logo's
/// variant follows the theme (blue B in light mode, white B in dark
/// mode, rebrand 2026-12-09).
class DolphinButton extends StatelessWidget {
  const DolphinButton({
    required this.onPressed,
    required this.tooltip,
    this.size = 48,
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
        color: isDark
            ? BlablaXColors.surfaceElevatedDark
            : BlablaXColors.surfaceSubtleLight,
        border: Border.all(
          color: BlablaXColors.blue.withOpacity(0.45),
          width: 1.5,
        ),
        boxShadow: BlablaXShadows.floating(isDark: isDark),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: Tooltip(
            message: tooltip,
            child: const Padding(
              padding: EdgeInsets.all(7),
              child: DolphinLogo(size: 34),
            ),
          ),
        ),
      ),
    );
  }
}

/// The composer's send button (item 44 reference, restyled in the
/// polish round — item 52: the old bubble-mark shape, three rounded
/// corners and one sharp "tail" corner, read as inconsistent next to
/// the pill composer and the circular dolphin button). It is now a
/// CIRCLE, the same corner language as the dolphin quick-reaction
/// button beside it and the gradient action buttons elsewhere: same
/// 44 px size, same blue gradient, same floating shadow,
/// white send arrow. The composer pill stays a 28 px-radius pill;
/// every button in its row is a circle.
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

/// The dolphin swimming: a gentle side-to-side glide with a small bob,
/// used while the AI is thinking and as the loading indicator (stretch).
/// Repeating by design — callers must not use it where a test waits
/// for the tree to settle with `pumpAndSettle`.
class DolphinSwim extends StatefulWidget {
  const DolphinSwim({this.size = 48, super.key});

  final double size;

  @override
  State<DolphinSwim> createState() => _DolphinSwimState();
}

class _DolphinSwimState extends State<DolphinSwim>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 1600),
      vsync: this,
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (BuildContext context, Widget? child) {
        final double t = _controller.value * 2 * math.pi;
        return Transform.translate(
          offset:
              Offset(math.sin(t) * widget.size * 0.18, -math.sin(t).abs() * 4),
          child: Transform.rotate(
            angle: math.cos(t) * 0.08,
            child: child,
          ),
        );
      },
      child: DolphinLogo(size: widget.size),
    );
  }
}

/// Dolphin empty state: the logo above a title and an optional hint
/// (stretch — replaces the plain "no chats" / "no messages yet" text).
/// Static on purpose: a repeating swim here would keep scheduling
/// frames forever, so any screen showing it could never settle in
/// widget tests (the loading/thinking states keep the swim — they are
/// transient, this one is not).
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
