import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/features/chat/presentation/widgets/dolphin_widgets.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';
import '../providers/auth_provider.dart';

/// Animated entry (item 24) shown BEFORE login on every cold start:
/// WHITE background (decided 2026-12-03, item 60 — the dark
/// background made the logo unclear), the BLUE-gradient dolphin logo
/// (rebrand 2026-12-03 21:58, confirmed 22:00: logo background white)
/// fading in, the slogan appearing beneath it in dark text (readable on
/// white in both themes), then a smooth transition into the app
/// (chats when signed in, login when signed out).
///
/// Timing: the animation runs ~1.2 s; the screen never leaves before
/// 1.4 s (so the brand moment is actually seen) and never waits past
/// 5 s for the session restore — a slow network must not trap the user
/// on the splash. Navigation goes to `/` and the router's redirect
/// sends a signed-out user to `/login`; if the restore lands after the
/// 5 s cap, the router redirects to `/` when auth completes.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  /// Minimum time on screen (the brand moment). Overridable in tests.
  static const Duration minDisplay = Duration(milliseconds: 1400);

  /// Hard cap: navigate even if the session restore is still running.
  static const Duration maxWait = Duration(milliseconds: 5000);

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _logoOpacity;
  late final Animation<double> _logoScale;
  late final Animation<double> _sloganOpacity;

  Timer? _minTimer;
  Timer? _maxTimer;
  bool _minElapsed = false;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 1200),
      vsync: this,
    );
    // Logo fades + grows in over the first half; the slogan fades in
    // during the second half, beneath it.
    _logoOpacity = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.55, curve: Curves.easeOut),
      ),
    );
    _logoScale = Tween<double>(begin: 0.88, end: 1).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.55, curve: Curves.easeOutCubic),
      ),
    );
    _sloganOpacity = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.45, 1.0, curve: Curves.easeOut),
      ),
    );
    _controller.forward();
    _minTimer = Timer(SplashScreen.minDisplay, () {
      _minElapsed = true;
      _maybeNavigate();
    });
    _maxTimer = Timer(SplashScreen.maxWait, _navigate);
  }

  @override
  void dispose() {
    _minTimer?.cancel();
    _maxTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  /// Navigates once the brand moment has played AND the session
  /// restore has settled (authenticated or not).
  void _maybeNavigate() {
    if (_navigated || !_minElapsed) return;
    final AuthState auth = ref.read(authProvider);
    if (auth.status == AuthStatus.initial ||
        auth.status == AuthStatus.loading) {
      return;
    }
    _navigate();
  }

  void _navigate() {
    if (_navigated || !mounted) return;
    _navigated = true;
    _minTimer?.cancel();
    _maxTimer?.cancel();
    context.go('/');
  }

  @override
  Widget build(BuildContext context) {
    // The session restore runs when authProvider is first watched;
    // navigate as soon as it settles (and the minimum display has
    // elapsed — _maybeNavigate re-checks that).
    ref.listen<AuthState>(authProvider, (_, AuthState next) {
      if (next.status == AuthStatus.authenticated ||
          next.status == AuthStatus.unauthenticated) {
        _maybeNavigate();
      }
    });
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Scaffold(
      // White in both themes, matching the native launch background
      // (@color/splash_background) so there is no dark flash between
      // the OS splash and this screen.
      backgroundColor: Colors.white,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            AnimatedBuilder(
              animation: _controller,
              builder: (BuildContext context, Widget? child) {
                return Opacity(
                  opacity: _logoOpacity.value,
                  child: Transform.scale(
                    scale: _logoScale.value,
                    child: child,
                  ),
                );
              },
              child: const DolphinLogo(
                key: Key('splash-logo'),
                size: 180,
              ),
            ),
            const SizedBox(height: BlablaXSpace.xl),
            AnimatedBuilder(
              animation: _controller,
              builder: (BuildContext context, Widget? child) {
                return Opacity(
                  opacity: _sloganOpacity.value,
                  child: child,
                );
              },
              child: Text(
                l10n.splashSlogan,
                key: const Key('splash-slogan'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      // Dark text on the white splash: readable in both
                      // themes (the slogan is NOT theme-dependent here).
                      color: BlablaXColors.textPrimaryLight,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.5,
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
