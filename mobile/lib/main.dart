import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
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
