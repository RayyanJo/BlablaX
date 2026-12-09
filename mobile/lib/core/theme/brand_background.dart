import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:blablax/core/theme/design_tokens.dart';

/// The deep-blue identity background (rebrand 2026-12-09 12:18,
/// approved mockup v4): the SAME vertical gradient as the launcher
/// icon ([BlablaXColors.brandDeepGradient]) with a subtle wave
/// pattern — the waves from the approved login/splash mockup, drawn
/// as light vector strokes, never a heavy image.
///
/// Static on purpose: the waves do not animate, so screens using
/// this background can still settle in widget tests. Used by the
/// splash screen and the login screen (the only two full-screen
/// identity surfaces); chat UI keeps its own backgrounds.
class BrandBackground extends StatelessWidget {
  const BrandBackground({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: BlablaXColors.brandDeepGradient,
      ),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          const CustomPaint(painter: _BrandWavesPainter()),
          child,
        ],
      ),
    );
  }
}

/// Three gentle sine waves across the surface, in
/// [BlablaXColors.brandWave] (white at low opacity). The waves sit
/// low and drift horizontally, like the approved mockup: one near
/// the top third, two across the bottom half. Pure geometry —
/// deterministic for a given size, no assets, no animation.
class _BrandWavesPainter extends CustomPainter {
  const _BrandWavesPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = BlablaXColors.brandWave
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..isAntiAlias = true;
    _wave(canvas, size, paint,
        baseY: size.height * 0.30, amplitude: size.height * 0.035,
        phase: 0.0);
    _wave(canvas, size, paint,
        baseY: size.height * 0.68, amplitude: size.height * 0.05,
        phase: 1.4);
    _wave(canvas, size, paint,
        baseY: size.height * 0.78, amplitude: size.height * 0.045,
        phase: 2.6);
  }

  void _wave(Canvas canvas, Size size, Paint paint,
      {required double baseY,
      required double amplitude,
      required double phase}) {
    final Path path = Path();
    const int steps = 48;
    for (int i = 0; i <= steps; i++) {
      final double x = size.width * i / steps;
      final double y = baseY +
          math.sin(i / steps * math.pi * 2 + phase) * amplitude +
          math.sin(i / steps * math.pi * 4 + phase * 2) * amplitude * 0.35;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
