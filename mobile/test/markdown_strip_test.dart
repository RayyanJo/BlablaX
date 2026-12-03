import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/core/utils/markdown_strip.dart';

void main() {
  group('stripMarkdownSymbols', () {
    test('removes bold markers', () {
      expect(stripMarkdownSymbols('**bold** and __also bold__'),
          'bold and also bold');
    });

    test('removes heading markers at line starts', () {
      expect(
        stripMarkdownSymbols('# Title\n## Subtitle\nbody text'),
        'Title\nSubtitle\nbody text',
      );
    });

    test('removes inline-code backticks and fenced blocks', () {
      expect(stripMarkdownSymbols('run `code` here'), 'run code here');
      expect(
        stripMarkdownSymbols('```dart\nprint("hi");\n```'),
        'print("hi");',
      );
    });

    test('removes quote markers and rule lines', () {
      expect(
        stripMarkdownSymbols('> quoted line\n---\nplain'),
        'quoted line\nplain',
      );
    });

    test('leaves ordinary text, math, identifiers and hashtags alone', () {
      expect(stripMarkdownSymbols('2 * 3 = 6'), '2 * 3 = 6');
      expect(stripMarkdownSymbols('use snake_case here'), 'use snake_case here');
      expect(stripMarkdownSymbols('#hashtag and C#'), '#hashtag and C#');
      expect(stripMarkdownSymbols('مرحبا، كيف حالك؟'), 'مرحبا، كيف حالك؟');
    });

    test('handles a typical markdown-heavy AI reply', () {
      expect(
        stripMarkdownSymbols(
          '## Summary\nHere is **the answer**:\n- first `step`\n- second step',
        ),
        'Summary\nHere is the answer:\n- first step\n- second step',
      );
    });
  });
}
