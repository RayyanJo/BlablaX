import 'package:dio/dio.dart';

import '../../../core/errors/app_exceptions.dart';

/// Free, no-key message translation via MyMemory
/// (`https://api.mymemory.translated.net/get`), the only free provider
/// with a no-key JSON API that answers at all from this environment.
///
/// STATUS (fix round, item 20 — 2026-12-09): NOT WIRED TO ANY UI.
/// A live call from the sandbox returns HTTP 429 with
/// "YOU USED ALL AVAILABLE FREE TRANSLATIONS FOR TODAY" — the shared
/// sandbox egress IP has exhausted MyMemory's anonymous daily quota
/// (5,000 chars/day/IP), so no successful translation could be
/// verified here. LibreTranslate.com now requires an API key, the
/// public Argos instance returns empty responses, Google's free
/// endpoint is bot-blocked from this IP, and Lingva reports its
/// provider unavailable. Per the round brief, no translate button
/// ships until one live translation verifies (e.g. from the phone,
/// whose own IP carries its own quota, or after the daily reset).
/// This client is complete and unit-tested so wiring the button is a
/// one-step UI change once that verification lands: it maps the quota
/// case to [TranslationQuotaException] (honest "try again tomorrow"
/// message) instead of ever showing a fake translation.
///
/// Anonymous quota note: without an email parameter MyMemory allows
/// ~5,000 chars/day per IP. A production app that translates a lot
/// would need the `de=` email parameter (50,000 chars/day) or its own
/// LibreTranslate instance — both need a decision, not a secret.
class TranslationService {
  TranslationService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: 'https://api.mymemory.translated.net',
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 30),
              ),
            );

  final Dio _dio;

  /// Translates [text] from [sourceLang] to [targetLang] (ISO 639-1,
  /// e.g. 'en', 'ar'). Pass 'auto' as [sourceLang] to let the client
  /// guess from the script (Arabic letters → 'ar', otherwise 'en'):
  /// MyMemory needs an explicit pair and has no reliable auto-detect.
  /// Returns the translated text, or throws [TranslationException]
  /// ([TranslationQuotaException] when the free daily quota is spent).
  Future<String> translate(
    String text, {
    String sourceLang = 'auto',
    required String targetLang,
  }) async {
    final String trimmed = text.trim();
    if (trimmed.isEmpty) return '';
    final String source =
        sourceLang == 'auto' ? _detectLanguage(trimmed) : sourceLang;
    if (source == targetLang) return trimmed;
    try {
      final Response<Map<String, dynamic>> res =
          await _dio.get<Map<String, dynamic>>(
        '/get',
        queryParameters: <String, dynamic>{
          'q': trimmed,
          'langpair': '$source|$targetLang',
        },
      );
      final Map<String, dynamic> data = res.data ?? <String, dynamic>{};
      final int status = (data['responseStatus'] as num?)?.toInt() ?? 200;
      final String translated =
          (data['responseData'] as Map<String, dynamic>?)?['translatedText']
                  as String? ??
              '';
      if (status == 429 || translated.startsWith('MYMEMORY WARNING')) {
        throw const TranslationQuotaException(
          'Translation limit reached for today — please try again tomorrow.',
        );
      }
      if (status != 200 || translated.isEmpty) {
        throw const TranslationException(
          'Translation is unavailable right now.',
        );
      }
      return translated;
    } on TranslationException {
      rethrow;
    } on DioException catch (e) {
      if (e.response?.statusCode == 429) {
        throw const TranslationQuotaException(
          'Translation limit reached for today — please try again tomorrow.',
        );
      }
      throw const TranslationException(
        'Translation is unavailable right now. Check your connection and try again.',
      );
    }
  }

  /// Script heuristic for auto-detect: any Arabic-script letter means
  /// Arabic, otherwise English. Only 'ar'/'en' are supported — the two
  /// languages the app localises.
  static String _detectLanguage(String text) {
    for (final int rune in text.runes) {
      if (rune >= 0x0600 && rune <= 0x06FF) return 'ar';
    }
    return 'en';
  }
}

/// A translation failure with a user-facing message. Never thrown with
/// a fake/placeholder translation attached.
class TranslationException extends AppException {
  const TranslationException(super.message);
}

/// The free provider's daily quota is spent (MyMemory 429). The
/// message says when to retry; the UI must show it, not a translation.
class TranslationQuotaException extends TranslationException {
  const TranslationQuotaException(super.message);
}
