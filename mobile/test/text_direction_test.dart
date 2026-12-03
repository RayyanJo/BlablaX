import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/core/utils/text_direction.dart';

void main() {
  group('detectTextDirection', () {
    test('English text is LTR', () {
      expect(detectTextDirection('Hello world'), TextDirection.ltr);
      expect(detectTextDirection('hello'), TextDirection.ltr);
    });

    test('Arabic text is RTL', () {
      expect(detectTextDirection('مرحبا بالعالم'), TextDirection.rtl);
      expect(detectTextDirection('أهلا'), TextDirection.rtl);
    });

    test('Hebrew text is RTL', () {
      expect(detectTextDirection('שלום'), TextDirection.rtl);
    });

    test('weak characters before the first strong one are skipped', () {
      expect(detectTextDirection('  "Hello"'), TextDirection.ltr);
      expect(detectTextDirection('123 مرحبا'), TextDirection.rtl);
      expect(detectTextDirection('... hello'), TextDirection.ltr);
      expect(detectTextDirection('😀 hello'), TextDirection.ltr);
      expect(detectTextDirection('😀 مرحبا'), TextDirection.rtl);
    });

    test('the FIRST strong character decides, not the majority', () {
      expect(
        detectTextDirection('Hello مرحبا مرحبا مرحبا'),
        TextDirection.ltr,
      );
      expect(
        detectTextDirection('مرحبا Hello Hello Hello'),
        TextDirection.rtl,
      );
    });

    test('no strong character returns null (caller falls back to ambient)',
        () {
      expect(detectTextDirection(''), isNull);
      expect(detectTextDirection('12345'), isNull);
      expect(detectTextDirection('😀🎉'), isNull);
      expect(detectTextDirection(null), isNull);
    });
  });
}
