import 'package:flutter/material.dart';

import '../../core/theme/design_tokens.dart';

/// Premium shared widgets — the visual language that makes BlablaX feel
/// more polished than a plain messenger: gradient avatars, story rings
/// with a glowing online dot, glass cards, gradient FAB / send button,
/// and the teal AI badge. All read [BlablaXColors] tokens only.

/// Circular avatar with a gradient ring (story-style) and an optional
/// glowing online indicator dot.
class PremiumAvatar extends StatelessWidget {
  const PremiumAvatar({
    required this.label,
    this.imageUrl,
    this.radius = 28,
    this.showRing = false,
    this.isOnline = false,
    super.key,
  });

  final String label;
  final String? imageUrl;
  final double radius;
  final bool showRing;
  final bool isOnline;

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Widget avatar = CircleAvatar(
      radius: radius,
      backgroundColor: isDark
          ? BlablaXColors.surfaceSubtleDark
          : BlablaXColors.surfaceSubtleLight,
      backgroundImage:
          imageUrl != null ? NetworkImage(imageUrl!) : null,
      onBackgroundImageError: imageUrl != null ? (_, __) {} : null,
      child: imageUrl == null
          ? Text(
              label.isEmpty ? 'N' : label[0].toUpperCase(),
              style: TextStyle(
                fontSize: radius * 0.7,
                fontWeight: FontWeight.w700,
                color: BlablaXColors.violet,
              ),
            )
          : null,
    );

    final Widget ringed = showRing
        ? Container(
            padding: const EdgeInsets.all(2.5),
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: BlablaXColors.ringGradient,
            ),
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Theme.of(context).scaffoldBackgroundColor,
              ),
              child: avatar,
            ),
          )
        : avatar;

    if (!isOnline) return ringed;
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        ringed,
        PositionedDirectional(
          end: 0,
          bottom: 0,
          child: Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: BlablaXColors.online,
              border: Border.all(
                color: Theme.of(context).scaffoldBackgroundColor,
                width: 2.5,
              ),
              boxShadow: BlablaXShadows.glowTeal(),
            ),
          ),
        ),
      ],
    );
  }
}

/// Frosted-glass style card: translucent surface, soft border, soft shadow.
class GlassCard extends StatelessWidget {
  const GlassCard({
    required this.child,
    this.padding = const EdgeInsets.all(BlablaXSpace.lg),
    this.margin,
    this.onTap,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Widget card = Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: (isDark
                ? BlablaXColors.surfaceDark
                : BlablaXColors.surfaceLight)
            .withOpacity(0.85),
        borderRadius: BlablaXRadius.cardRadius,
        border: Border.all(
          color: isDark ? BlablaXColors.borderDark : BlablaXColors.borderLight,
        ),
        boxShadow: BlablaXShadows.card(isDark: isDark),
      ),
      child: child,
    );
    if (onTap == null) return card;
    return InkWell(
      onTap: onTap,
      borderRadius: BlablaXRadius.cardRadius,
      child: card,
    );
  }
}

/// Gradient circular action button — used for FAB and the send button.
class GradientActionButton extends StatelessWidget {
  const GradientActionButton({
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.size = 56,
    this.gradient = BlablaXColors.brandGradient,
    super.key,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final double size;
  final Gradient gradient;

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: gradient,
        boxShadow: BlablaXShadows.floating(isDark: isDark),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: Tooltip(
            message: tooltip ?? '',
            child: Icon(icon, color: Colors.white, size: size * 0.45),
          ),
        ),
      ),
    );
  }
}

/// Teal "AI" badge — always labelled with the word AI, never icon-only.
class AiBadge extends StatelessWidget {
  const AiBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: <Color>[BlablaXColors.teal, BlablaXColors.tealDeep],
        ),
        borderRadius: BorderRadius.circular(BlablaXRadius.pill),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(Icons.auto_awesome, size: 12, color: Colors.white),
          SizedBox(width: 4),
          Text(
            'AI',
            style: TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// Gradient unread-count pill.
class UnreadBadge extends StatelessWidget {
  const UnreadBadge({required this.count, super.key});

  final int count;

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: const BoxDecoration(
        gradient: BlablaXColors.brandGradient,
        borderRadius: BorderRadius.all(
          Radius.circular(BlablaXRadius.pill),
        ),
      ),
      child: Text(
        count > 99 ? '99+' : count.toString(),
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// Small section header used above grouped settings / list sections.
class SectionHeader extends StatelessWidget {
  const SectionHeader({required this.title, super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        BlablaXSpace.screenPadding,
        BlablaXSpace.xxl,
        BlablaXSpace.screenPadding,
        BlablaXSpace.sm,
      ),
      child: Text(
        title,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: BlablaXColors.violet,
              letterSpacing: 0.4,
            ),
      ),
    );
  }
}
