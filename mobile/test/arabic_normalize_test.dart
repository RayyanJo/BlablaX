import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/core/utils/arabic_normalize.dart';

void main() {
  test('unifies hamza and alef forms', () {
    expect(normalizeArabicText('أحمد'), 'احمد');
    expect(normalizeArabicText('إلى'), 'الي');
    expect(normalizeArabicText('مؤمن'), 'مومن');
    expect(normalizeArabicText('قارئ'), 'قاري');
  });

  test('unifies alef maksura and teh marbuta, strips diacritics', () {
    expect(normalizeArabicText('مدرسة'), 'مدرسه');
    expect(normalizeArabicText('عَلِيّ'), 'علي');
    expect(normalizeArabicText('مـرحـبـا'), 'مرحبا');
  });

  test('lower-cases Latin and collapses whitespace', () {
    expect(normalizeArabicText('  Hello   BlablaX '), 'hello blablax');
    expect(normalizeArabicText(''), '');
  });

  test('tokenizes', () {
    expect(arabicTokens('أحمد  في المدرسة'), ['احمد', 'في', 'المدرسه']);
  });
}
