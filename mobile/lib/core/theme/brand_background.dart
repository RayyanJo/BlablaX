import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:blablax/core/theme/design_tokens.dart';

/// The deep-blue identity background (rebrand 2026-12-09 12:18,
/// approved mockup v4): the SAME vertical gradient as the launcher
/// icon ([BlablaXColors.brandDeepGradient]) with a wave pattern —
/// the waves from the approved login/splash mockup, drawn as light
/// vector strokes, never a heavy image.
///
/// Waves: white strokes at a clearly visible opacity (fix round
/// 2026-12-09, item 3 — Ibrahim: the login background looked dark
/// with NO visible waves). Five waves span the surface — one near
/// the top, one near the top third, two across the bottom half, one
/// near the bottom — each with a fainter echo stroke, so they read
/// as waves on every screen, including behind the login form.
///
/// Animation (fix round 2026-12-09, item 2 — ONE splash, static
/// logo): only the waves move, and only when [animateWaves] is true
/// (the splash screen). They drift sideways slowly on a seamless
/// loop; the logo never moves. Everywhere else (login) the waves
/// are static, so those screens still settle in widget tests.
class BrandBackground extends StatefulWidget {
  const BrandBackground({required this.child, this.animateWaves = false, super.key});

  final Widget child;

  /// True on the splash screen only: the waves drift gently while
  /// the logo stays perfectly still.
  final bool animateWaves;

  @override
  State<BrandBackground> createState() => _BrandBackgroundState();
}

class _BrandBackgroundState extends State<BrandBackground>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;

  @override
  void initState() {
    super.initState();
    if (widget.animateWaves) {
      // One slow sideways drift per 16 s; the wave pattern is
      // periodic over the width, so the loop is seamless.
      _controller = AnimationController(
        duration: const Duration(seconds: 16),
        vsync: this,
      )..repeat();
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Widget waves = _controller == null
        ? const CustomPaint(painter: _BrandWavesPainter())
        : AnimatedBuilder(
            animation: _controller!,
            builder: (BuildContext context, Widget? child) {
              return CustomPaint(
                painter: _BrandWavesPainter(
                  phase: _controller!.value * 2 * math.pi,
                ),
              );
            },
          );
    return Container(
      decoration: const BoxDecoration(
        gradient: BlablaXColors.brandDeepGradient,
      ),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          waves,
          widget.child,
        ],
      ),
    );
  }
}

/// Five gentle sine waves across the surface, in
/// [BlablaXColors.brandWave] (white, clearly visible on the deep
/// gradient). Each wave is drawn twice — a main stroke and a fainter
/// echo 12 px below it — so the pattern reads as waves, not stray
/// lines. Pure geometry — deterministic for a given size (and phase),
/// no assets.
///
/// [phase] shifts the pattern sideways: the wave completes a whole
/// number of periods across the width, so phase 0 and phase 2π draw
/// the identical pattern and the splash loop never jumps.
class _BrandWavesPainter extends CustomPainter {
  const _BrandWavesPainter({this.phase = 0});

  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint main = Paint()
      ..color = BlablaXColors.brandWave
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..isAntiAlias = true;
    // Echo: the same white at 45% of the main stroke's opacity, so
    // it reads as a second, fainter wave line (withOpacity sets an
    // absolute alpha — scale the token's alpha instead).
    final Paint echo = Paint()
      ..color = BlablaXColors.brandWave
          .withAlpha((BlablaXColors.brandWave.alpha * 0.45).round())
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..isAntiAlias = true;
    // baseY, amplitude, phase offset — one near the top (visible
    // above the login logo), one near the top third, two across the
    // bottom half, one near the bottom (visible below the login form).
    const List<(double, double, double)> waves = <(double, double, double)>[
      (0.12, 0.030, 0.6),
      (0.30, 0.035, 0.0),
      (0.68, 0.050, 1.4),
      (0.78, 0.045, 2.6),
      (0.90, 0.030, 3.8),
    ];
    for (final (double, double, double) wave in waves) {
      final double baseY = size.height * wave.$1;
      final double amplitude = size.height * wave.$2;
      _wave(canvas, size, main,
          baseY: baseY, amplitude: amplitude, phase: wave.$3);
      _wave(canvas, size, echo,
          baseY: baseY + 12, amplitude: amplitude, phase: wave.$3);
    }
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
          math.sin(i / steps * math.pi * 2 + phase + this.phase) *
              amplitude +
          math.sin(i / steps * math.pi * 4 + phase * 2 + this.phase * 2) *
              amplitude *
              0.35;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _BrandWavesPainter oldDelegate) =>
      oldDelegate.phase != phase;
}
