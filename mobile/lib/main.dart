import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/notifications/push_notification_service.dart';
import 'core/router/app_router.dart';
import 'features/ai/data/transcription_service.dart';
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
  // Tapping a foreground push banner opens its conversation (a banner
  // without a conversation id just dismisses). Wired here so the
  // notification service stays decoupled from the router.
  PushNotificationService.onOpenConversation =
      (String conversationId) => appRouter.push('/chat/$conversationId');
  runApp(
    ProviderScope(
      overrides: <Override>[
        localeProvider.overrideWith((ref) => savedLocale),
        transcribeLocaleProvider.overrideWith((ref) => savedTranscribeLocale),
        transcribeStyleProvider.overrideWith((ref) => savedTranscribeStyle),
      ],
      child: const BlablaXApp(),
    ),
  );
}
