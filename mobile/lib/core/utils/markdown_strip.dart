/// Minimal Markdown-marker stripping for AI replies, display-only.
///
/// AI models answer in Markdown (`**bold**`, `# headings`, `` `code` ``,
/// fenced blocks), but the AI chat screen renders plain [Text] — there
/// is no Markdown renderer in the app (no `flutter_markdown`
/// dependency, deliberately: adding one would fetch a new package).
/// Until a real Markdown renderer lands, the reply is shown with the
/// markers removed so the user reads the words, not the symbols.
///
/// Conservative on purpose — only markers that are unambiguous at the
/// place they appear are removed:
/// - fenced-code delimiters (a line that is only `` ``` `` or
///   `` ```dart ``) and `---` / `***` / `___` rule lines are dropped;
/// - `#` heading markers and `>` quote markers only at a line start;
/// - `**` / `__` bold markers and `` ` `` inline-code backticks
///   anywhere (single `*` / `_` are kept, so `2 * 3` and `snake_case`
///   survive, and so do `#hashtag` and `C#`).
///
/// The stored message content is never changed — this runs at render
/// time only, and only for assistant replies (the user's own text is
/// shown exactly as typed).
String stripMarkdownSymbols(String text) {
  final List<String> out = <String>[];
  for (final String line in text.split('\n')) {
    final String trimmed = line.trim();
    // Fenced code block delimiters carry no content of their own.
    if (RegExp(r'^```\w*$').hasMatch(trimmed)) continue;
    // Horizontal rules are decoration, not content.
    if (trimmed == '---' || trimmed == '***' || trimmed == '___') continue;
    String cleaned = line;
    // "# Title" -> "Title" (only at the line start, with a space, so
    // "#hashtag" is untouched).
    cleaned = cleaned.replaceFirst(RegExp(r'^\s*#{1,6}\s+'), '');
    // "> quoted" -> "quoted" (only at the line start).
    cleaned = cleaned.replaceFirst(RegExp(r'^\s*>\s?'), '');
    // Bold markers and inline-code backticks.
    cleaned = cleaned.replaceAll('**', '').replaceAll('__', '');
    cleaned = cleaned.replaceAll('`', '');
    out.add(cleaned);
  }
  return out.join('\n').trim();
}
