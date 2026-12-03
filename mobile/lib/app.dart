import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/notifications/push_notification_service.dart';
import 'features/settings/presentation/screens/settings_screen.dart';
import 'l10n/gen/app_localizations.dart';

/// Root widget for the BlablaX app.
class BlablaXApp extends ConsumerWidget {
  const BlablaXApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Settings owns the theme choice; the app rebuilds when it changes.
    final ThemeMode themeMode = ref.watch(themeModeProvider);
    // Settings also owns the language override (null = system language).
    // Watching it here makes a language change apply instantly, with the
    // whole UI (including RTL direction) rebuilding on the spot.
    final Locale? localeOverride = ref.watch(localeProvider);
    return MaterialApp.router(
      routerConfig: appRouter,
      // Root overlay above the Navigator: foreground push banners are
      // inserted here (see rootOverlayKey) so they slide in from the top
      // over the app bar, like a system notification.
      builder: (BuildContext context, Widget? child) {
        return Overlay(
          key: rootOverlayKey,
          initialEntries: <OverlayEntry>[
            OverlayEntry(
              builder: (BuildContext context) =>
                  child ?? const SizedBox.shrink(),
            ),
          ],
        );
      },
      // Root messenger key: lets the foreground push listener reach the
      // overlay to show a top banner without a BuildContext (see
      // push_notification_service).
      scaffoldMessengerKey: rootScaffoldMessengerKey,
      themeMode: themeMode,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      locale: localeOverride,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('en'),
        Locale('ar'),
      ],
      localeResolutionCallback: (locale, supportedLocales) {
        // An explicit choice in Settings always wins over the device.
        if (localeOverride != null) return localeOverride;
        if (locale == null) return supportedLocales.first;
        for (final supported in supportedLocales) {
          if (supported.languageCode == locale.languageCode) {
            return supported;
          }
        }
        return supportedLocales.first;
      },
      onGenerateTitle: (context) => AppLocalizations.of(context).appName,
    );
  }
}
