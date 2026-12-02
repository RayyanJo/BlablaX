/// Arabic text normalisation for search — the Flutter mirror of
/// `backend/src/messages/arabic-normalize.ts`.
///
/// The search box normalises the query with [normalizeArabicText] before
/// sending it, so the server and the client agree on what "the same word"
/// means. Keep the rules in sync with the backend; the test cases in
/// `test/arabic_normalize_test.dart` are the shared contract.
///
/// Rules (for search only — display text is never rewritten):
/// hamza forms أإآٱ → ا, ؤ → و, ئ → ي; alef maksura ى → ي; teh marbuta
/// ة → ه; diacritics and tatweel stripped; Latin lower-cased.
String normalizeArabicText(String input) {
  if (input.isEmpty) return '';
  var out = input
      .replaceAll(RegExp('[أإآٱ]'), 'ا')
      .replaceAll('ؤ', 'و')
      .replaceAll('ئ', 'ي')
      .replaceAll('ى', 'ي')
      .replaceAll('ة', 'ه')
      // U+064B–U+0652 diacritics, U+0670 superscript alef, U+0640 tatweel.
      .replaceAll(RegExp('[ً-ٰٓـ]'), '');
  out = out.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
  return out;
}

/// Split normalised text into search tokens.
List<String> arabicTokens(String input) {
  final String normalized = normalizeArabicText(input);
  return normalized.isEmpty ? <String>[] : normalized.split(' ');
}
