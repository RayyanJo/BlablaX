import 'package:flutter/widgets.dart';

/// Per-message text direction, from the first strong directional
/// character (Unicode bidi algorithm, first-strong rule).
///
/// The app runs in an Arabic (RTL) locale, so without this every message
/// — including English ones — inherits RTL: English typing started at the
/// right and English bubbles were right-aligned. Latin/Greek/Cyrillic
/// letters resolve to [TextDirection.ltr], Arabic/Hebrew letters to
/// [TextDirection.rtl].
///
/// Digits, punctuation, spaces and emoji are weak/neutral and are skipped:
/// "123 hello" is LTR (the `h` is the first strong character) and
/// "123 مرحبا" is RTL. Returns null when there is no strong character at
/// all (empty text, digits only, emoji only) — callers fall back to the
/// ambient [Directionality] so an empty composer follows the app locale.
TextDirection? detectTextDirection(String? text) {
  if (text == null) return null;
  for (final int rune in text.runes) {
    if (_isStrongRtl(rune)) return TextDirection.rtl;
    if (_isStrongLtr(rune)) return TextDirection.ltr;
  }
  return null;
}

/// Strong RTL scripts: Hebrew, Arabic and its presentation forms.
bool _isStrongRtl(int rune) =>
    (rune >= 0x0590 && rune <= 0x05FF) || // Hebrew
    (rune >= 0x0600 && rune <= 0x06FF) || // Arabic
    (rune >= 0x0750 && rune <= 0x077F) || // Arabic Supplement
    (rune >= 0x08A0 && rune <= 0x08FF) || // Arabic Extended-A
    (rune >= 0xFB50 && rune <= 0xFDFF) || // Arabic Presentation Forms-A
    (rune >= 0xFE70 && rune <= 0xFEFF); // Arabic Presentation Forms-B

/// Strong LTR scripts: Latin, Greek, Cyrillic, Armenian, Georgian.
bool _isStrongLtr(int rune) =>
    (rune >= 0x0041 && rune <= 0x005A) || // A-Z
    (rune >= 0x0061 && rune <= 0x007A) || // a-z
    (rune >= 0x00C0 && rune <= 0x00FF) || // Latin-1 letters (excl. × ÷)
    (rune >= 0x0100 && rune <= 0x024F) || // Latin Extended-A/B
    (rune >= 0x0370 && rune <= 0x03FF) || // Greek
    (rune >= 0x0400 && rune <= 0x04FF) || // Cyrillic
    (rune >= 0x0530 && rune <= 0x058F) || // Armenian
    (rune >= 0x10A0 && rune <= 0x10FF); // Georgian
