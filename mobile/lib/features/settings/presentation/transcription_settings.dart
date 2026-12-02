import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../ai/data/transcription_locales.dart';
import '../../ai/data/transcription_service.dart';

/// Transcription preferences (Council proposal 3), persisted with
/// SharedPreferences so they survive restarts. Same pattern as the
/// language choice in settings_screen.dart.

const String _transcribeLocalePrefsKey = 'blablax_transcribe_locale';
const String _transcribeStylePrefsKey = 'blablax_transcribe_style';

/// Locale id for transcription (default 'auto'). See transcription_locales.dart.
final transcribeLocaleProvider = StateProvider<String>((ref) => 'auto');

/// Transcript output style (default: as spoken, dialect included).
final transcribeStyleProvider =
    StateProvider<TranscriptOutputStyle>((ref) => TranscriptOutputStyle.verbatim);

Future<void> persistTranscribeLocale(String localeId) async {
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  await prefs.setString(_transcribeLocalePrefsKey, localeId);
}

Future<void> persistTranscribeStyle(TranscriptOutputStyle style) async {
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  await prefs.setString(_transcribeStylePrefsKey, style.name);
}

/// Load the saved transcription preferences (`null` = nothing saved yet).
Future<({String localeId, TranscriptOutputStyle style})>
    loadSavedTranscribePrefs() async {
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  final String localeId =
      prefs.getString(_transcribeLocalePrefsKey) ?? 'auto';
  final String styleRaw =
      prefs.getString(_transcribeStylePrefsKey) ?? 'verbatim';
  return (
    localeId: findTranscriptionLocale(localeId).id,
    style: styleRaw == 'msa'
        ? TranscriptOutputStyle.msa
        : TranscriptOutputStyle.verbatim,
  );
}
