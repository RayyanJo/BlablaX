import {
  normalizeArabicText,
  arabicTokens,
  trigramSimilarity,
  rankSearchResults,
} from './arabic-normalize';

describe('normalizeArabicText', () => {
  it('unifies hamza and alef forms', () => {
    expect(normalizeArabicText('أحمد')).toBe('احمد');
    expect(normalizeArabicText('إلى')).toBe('الي');
    expect(normalizeArabicText('آمال')).toBe('امال');
    expect(normalizeArabicText('مؤمن')).toBe('مومن');
    expect(normalizeArabicText('قارئ')).toBe('قاري');
  });

  it('unifies alef maksura and teh marbuta', () => {
    expect(normalizeArabicText('علي')).toBe('علي');
    expect(normalizeArabicText('مدرسة')).toBe('مدرسه');
    expect(normalizeArabicText('حياة')).toBe('حياه');
  });

  it('strips diacritics and tatweel', () => {
    expect(normalizeArabicText('عَلِيّ')).toBe('علي');
    expect(normalizeArabicText('مـرحـبـا')).toBe('مرحبا');
    expect(normalizeArabicText('السَّلامُ')).toBe('السلام');
  });

  it('lower-cases Latin and collapses whitespace', () => {
    expect(normalizeArabicText('  Hello   BlablaX ')).toBe('hello blablax');
    expect(normalizeArabicText('')).toBe('');
  });

  it('tokenizes', () => {
    expect(arabicTokens('أحمد  في المدرسة')).toEqual(['احمد', 'في', 'المدرسه']);
    expect(arabicTokens('   ')).toEqual([]);
  });
});

describe('trigramSimilarity', () => {
  it('is 1 for identical strings and 0 for unrelated ones', () => {
    expect(trigramSimilarity('احمد', 'احمد')).toBe(1);
    expect(trigramSimilarity('احمد', 'xyz')).toBe(0);
  });

  it('is high for a one-letter typo', () => {
    expect(trigramSimilarity('احمد', 'احمذ')).toBeGreaterThan(0.5);
  });
});

describe('rankSearchResults', () => {
  const items = [
    { id: '1', text: 'أحمد في المدرسة' },
    { id: '2', text: 'السلام عليكم' },
    { id: '3', text: 'أحمد ذهب إلى السوق' },
  ];

  it('finds hamza variants with an exact score of 1', () => {
    const hits = rankSearchResults(items, (m) => m.text, 'احمد');
    expect(hits.map((h) => h.item.id)).toEqual(['1', '3']);
    expect(hits.every((h) => h.score === 1)).toBe(true);
  });

  it('finds a typo via trigram similarity, below exact matches', () => {
    const hits = rankSearchResults(items, (m) => m.text, 'احمذ');
    expect(hits.map((h) => h.item.id)).toEqual(['1', '3']);
    expect(hits[0].score).toBeLessThan(1);
    expect(hits[0].score).toBeGreaterThanOrEqual(0.3);
  });

  it('returns nothing for unrelated queries or empty queries', () => {
    expect(rankSearchResults(items, (m) => m.text, 'xyz')).toEqual([]);
    expect(rankSearchResults(items, (m) => m.text, '   ')).toEqual([]);
  });
});
