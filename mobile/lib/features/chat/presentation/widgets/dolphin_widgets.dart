import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:blablax/core/theme/design_tokens.dart';

/// The bundled BlablaX dolphin logo (transparent PNG derived from the
/// approved `blablax-logo-dolphin.webp` — the webp itself is bundled too
/// under the same folder). The PNG has a transparent background so the
/// dolphin floats on any surface, dark or light.
const String kDolphinLogoAsset = 'assets/images/blablax-logo-dolphin.png';

/// The dolphin logo, with a graceful fallback if the asset ever fails
/// to load (a violet circle with a chat mark — never a blank hole).
class DolphinLogo extends StatelessWidget {
  const DolphinLogo({required this.size, super.key});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      kDolphinLogoAsset,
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

/// A dolphin message: the logo leaping once when it appears (a short
/// rise + settle, ~700 ms) and then resting still. One-shot on purpose:
/// a looping animation inside a message list would keep every frame
/// busy and would never let widget tests settle.
class LeapingDolphin extends StatefulWidget {
  const LeapingDolphin({this.size = 120, super.key});

  final double size;

  @override
  State<LeapingDolphin> createState() => _LeapingDolphinState();
}

class _LeapingDolphinState extends State<LeapingDolphin>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _rise;
  late final Animation<double> _tilt;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 700),
      vsync: this,
    );
    _rise = Tween<double>(begin: 16, end: 0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutBack),
    );
    _tilt = Tween<double>(begin: -0.12, end: 0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );
    _controller.forward();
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
        return Transform.translate(
          offset: Offset(0, _rise.value),
          child: Transform.rotate(angle: _tilt.value, child: child),
        );
      },
      child: DolphinLogo(size: widget.size),
    );
  }
}

/// The composer's dolphin quick-reaction button (item 42, Messenger
/// Like-button style): shown when the text field is empty, replacing
/// Send. A dark violet disc with the dolphin inside — the logo's own
/// violet strokes stay legible on it in both themes.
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
        color:
            isDark ? BlablaXColors.surfaceElevatedDark : const Color(0xFFEDEAFA),
        border: Border.all(
          color: BlablaXColors.violet.withOpacity(0.45),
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

/// The composer's send button (item 44 reference): the gradient bubble
/// mark — a violet-indigo gradient bubble shape (rounded, tail corner)
/// with a white send arrow. Sits inside the pill at its end.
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
        gradient: BlablaXColors.chatOutgoingGradient,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(size * 0.36),
          topRight: Radius.circular(size * 0.36),
          bottomLeft: Radius.circular(size * 0.36),
          bottomRight: Radius.circular(size * 0.09),
        ),
        boxShadow: BlablaXShadows.floating(isDark: isDark),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(size * 0.36),
            topRight: Radius.circular(size * 0.36),
            bottomLeft: Radius.circular(size * 0.36),
            bottomRight: Radius.circular(size * 0.09),
          ),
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
          offset: Offset(math.sin(t) * widget.size * 0.18, -math.sin(t).abs() * 4),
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
