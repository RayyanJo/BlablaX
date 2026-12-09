import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/notifications/push_notification_service.dart';
import 'core/router/app_router.dart';
import 'core/router/auth_state.dart';
import 'features/ai/data/transcription_service.dart';
import 'features/settings/data/sound_service.dart';
import 'features/settings/presentation/screens/settings_screen.dart';
import 'features/settings/presentation/transcription_settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await dotenv.load(fileName: '.env');
  } catch (_) {
    // No .env present (e.g. first run / CI). Continue with the defaults
    // defined in AppConstants; no secrets are hardcoded here.
    debugPrint('BlablaX: .env not found, continuing with defaults.');
  }
  // Tapping a foreground push banner OR a system notification opens its
  // conversation (a tap without a conversation id just opens the app).
  // Wired BEFORE PushNotificationService.initialize() so a tap that
  // launched the app from terminated state can be routed as soon as
  // the service reads it, and so the background-tap listener registered
  // in initialize() can route immediately. Wired here so the
  // notification service stays decoupled from the router. When the
  // payload carried a message id, the chat opens scrolled to that
  // message (`?messageId=`, same as the Starred hub).
  PushNotificationService.onOpenConversation =
      (String conversationId, String? messageId) {
    final Uri location = messageId == null
        ? Uri(path: '/chat/$conversationId')
        : Uri(
            path: '/chat/$conversationId',
            queryParameters: <String, String>{'messageId': messageId},
          );
    appRouter.push(location.toString());
  };
  // Push notifications (step 4): Firebase + FCM. Guarded — a build
  // without google-services.json (or a failed init) must never block
  // startup; push is simply unavailable then.
  try {
    await Firebase.initializeApp();
    await PushNotificationService.initialize();
  } catch (_) {
    debugPrint('BlablaX: Firebase unavailable, continuing without push.');
  }
  // Restore the saved language choice (null = system language) before
  // the first frame, so the app opens in the language the user picked.
  Locale? savedLocale;
  try {
    savedLocale = await loadSavedLocale();
  } catch (_) {
    savedLocale = null;
  }
  // Restore the saved transcription preferences the same way.
  String savedTranscribeLocale = 'auto';
  TranscriptOutputStyle savedTranscribeStyle = TranscriptOutputStyle.verbatim;
  try {
    final prefs = await loadSavedTranscribePrefs();
    savedTranscribeLocale = prefs.localeId;
    savedTranscribeStyle = prefs.style;
  } catch (_) {
    // Defaults stand: transcription prefs are not critical to startup.
  }
  // Restore the saved sounds choice (default ON) the same way.
  bool savedSoundsEnabled = true;
  try {
    savedSoundsEnabled = await loadSavedSoundEnabled();
  } catch (_) {
    // Default ON stands: sounds are not critical to startup.
  }
  // Restore the saved theme choice (default Light) the same way.
  ThemeMode savedThemeMode = ThemeMode.light;
  try {
    savedThemeMode = await loadSavedThemeMode();
  } catch (_) {
    // Default Light stands: theme is not critical to startup.
  }
  // Restore the saved image-quality choice (default Compressed).
  String savedImageQuality = 'compressed';
  try {
    savedImageQuality = await loadSavedImageQuality();
  } catch (_) {
    // Default Compressed stands.
  }
  runApp(
    ProviderScope(
      overrides: <Override>[
        localeProvider.overrideWith((ref) => savedLocale),
        transcribeLocaleProvider.overrideWith((ref) => savedTranscribeLocale),
        transcribeStyleProvider.overrideWith((ref) => savedTranscribeStyle),
        soundEnabledProvider.overrideWith((ref) => savedSoundsEnabled),
        themeModeProvider.overrideWith((ref) => savedThemeMode),
        imageQualityProvider.overrideWith((ref) => savedImageQuality),
      ],
      child: const BlablaXApp(),
    ),
  );
  // A notification tap that launched the app from terminated state was
  // stashed during PushNotificationService.initialize(); deliver it
  // once the app is ready to land on the chat (see
  // [wirePendingNotificationTapDrain]).
  wirePendingNotificationTapDrain();
}

/// Whether a drain of the stashed terminated-launch tap is already
/// scheduled for the next frame. Guards [schedulePendingNotificationTapDrain]
/// so auth changes and navigations cannot stack callbacks.
bool _pendingTapDrainScheduled = false;

/// Schedules a drain of the stashed terminated-launch notification tap
/// for the next frame, once the app is ready to land on the chat:
/// signed in AND past the splash screen. A not-ready attempt consumes
/// nothing (see
/// [PushNotificationService.deliverPendingNotificationTapIfReady]) —
/// the retry comes from the next auth change or navigation.
void schedulePendingNotificationTapDrain() {
  if (_pendingTapDrainScheduled) return;
  _pendingTapDrainScheduled = true;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    _pendingTapDrainScheduled = false;
    PushNotificationService.deliverPendingNotificationTapIfReady(
      isAuthenticated: authState.value,
      currentLocation:
          appRouter.routerDelegate.currentConfiguration.uri.path,
    );
  });
}

/// Wires the terminated-launch tap drain: retry on every auth change
/// (session restore settling, sign-in after the login screen) and on
/// every navigation (the splash leaving, the login redirect landing).
/// Call once after runApp. A tap for a signed-out user simply waits
/// until they sign in; a tap with no conversation id stashes nothing.
@visibleForTesting
void wirePendingNotificationTapDrain() {
  authState.addListener(schedulePendingNotificationTapDrain);
  appRouter.routerDelegate.addListener(schedulePendingNotificationTapDrain);
  schedulePendingNotificationTapDrain();
}
