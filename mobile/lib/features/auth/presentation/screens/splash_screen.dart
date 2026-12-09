import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:blablax/core/theme/brand_background.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/features/chat/presentation/widgets/dolphin_widgets.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';
import '../providers/auth_provider.dart';

/// Entry (item 24) shown BEFORE login on every cold start: the
/// DEEP-BLUE identity background (rebrand 2026-12-09 12:18, approved
/// mockup v4 — the same gradient as the launcher icon and the login
/// screen) with the wave pattern, the WHITE B logo and the slogan
/// beneath it in white, then a smooth transition into the app (chats
/// when signed in, login when signed out). The old white splash +
/// blue swoosh is retired.
///
/// ONE splash (fix round 2026-12-09, item 2 — Ibrahim: the splash
/// showed TWICE, logo + background, then logo + slogan + waves):
/// the native launch frame (@drawable/launch_background — the same
/// gradient + the same white B at the same 180 dp size) and this
/// screen's first frame are identical, and the logo here is STATIC —
/// no fade-in, no scale, no movement. The ONLY motion on this screen
/// is the background waves drifting gently ([BrandBackground]
/// animateWaves). The slogan is static too, so the handoff from the
/// native frame reads as one continuous splash, not a second one.
///
/// Timing: the screen never leaves before 2.5 s (the brand moment is
/// actually seen — slightly longer than the old 1.4 s, per Ibrahim)
/// and never waits past 5 s for the session restore — a slow network
/// must not trap the user on the splash. Navigation goes to `/` and
/// the router's redirect sends a signed-out user to `/login`; if the
/// restore lands after the 5 s cap, the router redirects to `/` when
/// auth completes.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  /// Minimum time on screen (the brand moment). Overridable in tests.
  static const Duration minDisplay = Duration(milliseconds: 2500);

  /// Hard cap: navigate even if the session restore is still running.
  static const Duration maxWait = Duration(milliseconds: 5000);

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  Timer? _minTimer;
  Timer? _maxTimer;
  bool _minElapsed = false;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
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
      // Solid top stop of the identity gradient: any pixel the
      // gradient body does not cover still matches (same as the
      // login screen, and the native launch background's fallback).
      backgroundColor: BlablaXColors.brandDeepTop,
      body: BrandBackground(
        // Only the waves move — the logo and slogan are static.
        animateWaves: true,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const DolphinLogo(
                key: Key('splash-logo'),
                size: 180,
                // Deep-blue surface in both themes: the white B.
                variant: BlablaXLogoVariant.dark,
              ),
              const SizedBox(height: BlablaXSpace.xl),
              Text(
                l10n.splashSlogan,
                key: const Key('splash-slogan'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      // White text on the deep-blue splash: readable
                      // in both themes (the slogan is NOT
                      // theme-dependent here).
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.5,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
