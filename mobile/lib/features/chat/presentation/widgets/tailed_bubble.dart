import 'package:flutter/material.dart';
import 'package:blablax/core/theme/design_tokens.dart';

/// A chat bubble with a speech tail (item 44 reference).
///
/// The body and the tail are painted in ONE [CustomPaint] with the same
/// [Paint] (one gradient shader over the whole shape), so the tail is
/// exactly the bubble's colour at that point — a separate tail widget
/// would show a seam on gradient bubbles. The tail sits at the bottom
/// corner on the sender's side: bottom-end for the user's own messages,
/// bottom-start for incoming ones, resolved through the ambient
/// [Directionality] so it mirrors correctly in Arabic RTL (matching
/// [BlablaXRadius.bubbleRadius], which flattens the same corner).
///
/// The reference: incoming dark slate-blue with a left tail, outgoing
/// blue gradient with a right tail, both on the dark
/// blue-black chat background.
class TailedBubble extends StatelessWidget {
  const TailedBubble({
    required this.isMine,
    required this.child,
    this.gradient,
    this.color,
    this.borderColor,
    super.key,
  }) : assert(
          gradient == null || color == null,
          'Pass either a gradient or a solid colour, not both.',
        );

  /// True for the user's own (outgoing) messages: tail at bottom-end.
  final bool isMine;

  /// Gradient fill (outgoing bubbles); null when [color] is set.
  final LinearGradient? gradient;

  /// Solid fill (incoming bubbles); null when [gradient] is set.
  final Color? color;

  /// Border for solid bubbles (incoming); gradient bubbles have none.
  final Color? borderColor;

  final Widget child;

  /// Tail size, shared with the painter.
  static const double tailHeight = 10;
  static const double tailWidth = 18;

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    // The tail protrudes below the body: reserve its height so the
    // painter can draw the body above it and the tail in the gap.
    final bool tailOnRight =
        (isMine && Directionality.of(context) == TextDirection.ltr) ||
            (!isMine && Directionality.of(context) == TextDirection.rtl);
    return CustomPaint(
      painter: TailedBubblePainter(
        gradient: gradient,
        color: color,
        borderColor: borderColor,
        tailOnRight: tailOnRight,
        isDark: isDark,
      ),
      child: Padding(
        padding: const EdgeInsets.only(bottom: tailHeight),
        child: child,
      ),
    );
  }
}

/// Paints the tailed bubble body + tail with one fill. Public (not
/// private) so tests can verify the fill paint without rasterizing:
/// `RepaintBoundary.toImage` hangs the `flutter test` runner in this
/// sandbox (verified with a minimal repro — the test body completes
/// and prints pixels, then the runner never reports the result), so
/// the regression test for item 63 asserts on [fillPaint] instead.
class TailedBubblePainter extends CustomPainter {
  TailedBubblePainter({
    required this.gradient,
    required this.color,
    required this.borderColor,
    required this.tailOnRight,
    required this.isDark,
  });

  final LinearGradient? gradient;
  final Color? color;
  final Color? borderColor;
  final bool tailOnRight;
  final bool isDark;

  static const double _radius = BlablaXRadius.bubble;
  static const double _flatCorner = 6;

  /// The tail's base sits on the bottom edge, [tailWidth] wide,
  /// starting this far from the tail-side edge.
  static const double _tailInset = 16;

  Path _bodyPath(double w, double h) {
    // The tail-side bottom corner is flattened (radius 6), like
    // BlablaXRadius.bubbleRadius — the tail grows out of that corner.
    final RRect body = RRect.fromRectAndCorners(
      Rect.fromLTWH(0, 0, w, h),
      topLeft: const Radius.circular(_radius),
      topRight: const Radius.circular(_radius),
      bottomLeft: Radius.circular(tailOnRight ? _radius : _flatCorner),
      bottomRight: Radius.circular(tailOnRight ? _flatCorner : _radius),
    );
    return Path()..addRRect(body);
  }

  /// Curved speech tail: a small nub hanging off the bottom edge.
  /// [h] is the body's bottom edge; the tip reaches [h] + tailHeight.
  Path _tailPath(double w, double h) {
    final double x0 =
        tailOnRight ? w - _tailInset - TailedBubble.tailWidth : _tailInset;
    final double x1 = tailOnRight
        ? w - _tailInset
        : _tailInset + TailedBubble.tailWidth;
    final double tipX = tailOnRight ? w - 2 : 2;
    final double tipY = h + TailedBubble.tailHeight;
    final Path tail = Path()..moveTo(x0, h - 0.5);
    // Two quadratic curves meeting at the tip: a soft nub, not a
    // sharp triangle (the reference tail is a small rounded point).
    tail.quadraticBezierTo(
      tailOnRight ? x0 + 5 : x0 - 5,
      h + TailedBubble.tailHeight,
      tipX,
      tipY,
    );
    tail.quadraticBezierTo(
      tailOnRight ? x1 - 3 : x1 + 3,
      h + 1,
      x1,
      h - 0.5,
    );
    tail.close();
    return tail;
  }

  /// The tail's two curved sides as an open path, for the border
  /// stroke — the base edge is never stroked (it would draw a line
  /// across the bubble's bottom).
  Path _tailStrokePath(double w, double h) {
    final double x0 =
        tailOnRight ? w - _tailInset - TailedBubble.tailWidth : _tailInset;
    final double x1 = tailOnRight
        ? w - _tailInset
        : _tailInset + TailedBubble.tailWidth;
    final double tipX = tailOnRight ? w - 2 : 2;
    final double tipY = h + TailedBubble.tailHeight;
    final Path stroke = Path()..moveTo(x0, h - 0.5);
    stroke.quadraticBezierTo(
      tailOnRight ? x0 + 5 : x0 - 5,
      h + TailedBubble.tailHeight,
      tipX,
      tipY,
    );
    stroke.quadraticBezierTo(
      tailOnRight ? x1 - 3 : x1 + 3,
      h + 1,
      x1,
      h - 0.5,
    );
    return stroke;
  }

  /// The fill paint for a bubble of [size]: the gradient shader when
  /// one is passed, else the solid [color]. Separated from [paint] so
  /// tests can assert on it directly (see the class doc).
  ///
  /// Item 63 (bug 51 NOT fixed on the phone): a Paint colour is NOT
  /// ignored when a shader is set — Skia modulates the shader output
  /// by the colour's alpha — so the old `..color = Colors.transparent`
  /// alongside the shader made every gradient bubble paint NOTHING.
  /// Own text (and own voice) bubbles rendered as white fill with
  /// white text on the light theme, while the widget tests only ever
  /// asserted the gradient was *passed in*, never that it painted.
  /// A shader is therefore always paired with an OPAQUE colour (white
  /// — its RGB is supplied by the shader); a colour is set WITHOUT a
  /// shader. Never a transparent colour with a shader.
  @visibleForTesting
  static Paint fillPaint({
    required LinearGradient? gradient,
    required Color? color,
    required Size size,
  }) {
    final Paint fill = Paint()..style = PaintingStyle.fill;
    final LinearGradient? fillGradient = gradient;
    if (fillGradient != null) {
      fill.shader = fillGradient.createShader(
        Rect.fromLTWH(0, 0, size.width, size.height),
      );
      fill.color = Colors.white;
    } else {
      fill.color = color ?? Colors.transparent;
    }
    return fill;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final double bodyHeight = size.height - TailedBubble.tailHeight;
    final Path body = _bodyPath(size.width, bodyHeight);
    final Path tail = _tailPath(size.width, bodyHeight);
    // One paint for body + tail: the gradient shader spans the whole
    // shape, so the tail is the gradient's colour at that spot.
    final Paint fill =
        fillPaint(gradient: gradient, color: color, size: size);
    // Soft shadow following the tailed shape (replaces the box shadow
    // the old Container decoration provided).
    canvas.drawShadow(
      Path()
        ..addPath(body, Offset.zero)
        ..addPath(tail, Offset.zero),
      Colors.black.withOpacity(isDark ? 0.45 : 0.12),
      6,
      false,
    );
    canvas.drawPath(body, fill);
    canvas.drawPath(tail, fill);
    if (borderColor != null) {
      final Paint border = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = borderColor!;
      canvas.drawPath(body, border);
      canvas.drawPath(_tailStrokePath(size.width, bodyHeight), border);
    }
  }

  @override
  bool shouldRepaint(covariant TailedBubblePainter oldDelegate) {
    return oldDelegate.gradient != gradient ||
        oldDelegate.color != color ||
        oldDelegate.borderColor != borderColor ||
        oldDelegate.tailOnRight != tailOnRight ||
        oldDelegate.isDark != isDark;
  }
}
