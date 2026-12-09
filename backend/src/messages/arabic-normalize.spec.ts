import {
  normalizeArabicText,
  arabicTokens,
  trigramSimilarity,
  rankSearchResults,
  stemArabicWord,
  expandArabicToken,
} from './arabic-normalize';

describe('stemArabicWord (light Arabic stemming, fix round 3)', () => {
  it('strips pronoun suffixes: قررنا → قرر, اتفقنا → اتفق', () => {
    expect(stemArabicWord('قررنا')).toBe('قرر');
    expect(stemArabicWord('اتفقنا')).toBe('اتفق');
    expect(stemArabicWord('رحنا')).toBe('رح');
  });

  it('strips verb prefixes: نروح → روح, يروح → روح, ستروح → روح', () => {
    expect(stemArabicWord('نروح')).toBe('روح');
    expect(stemArabicWord('يروح')).toBe('روح');
    expect(stemArabicWord('ستروح')).toBe('روح');
  });

  it('strips the article and conjunctions: المطعم → مطعم, فالمطعم → مطعم', () => {
    expect(stemArabicWord('المطعم')).toBe('مطعم');
    expect(stemArabicWord('فالمطعم')).toBe('مطعم');
    expect(stemArabicWord('الاجتماع')).toBe('اجتماع');
  });

  it('strips participle/verb prefixes: متفقين → تفق', () => {
    expect(stemArabicWord('متفقين')).toBe('تفق');
  });

  it('does not over-strip short words; م stays unless it marks a participle (مكان ≠ كان)', () => {
    expect(stemArabicWord('يوم')).toBe('يوم');
    expect(stemArabicWord('روح')).toBe('روح');
    // مدرسة keeps its م (مدرسه), so it cannot match masculine مدرس.
    expect(stemArabicWord('مدرسة')).toBe('مدرسه');
    expect(stemArabicWord('مكان')).toBe('مكان');
    expect(stemArabicWord('بنت')).toBe('بنت');
  });

  it('does not strip the افتعال ا: اتفق stays اتفق, احمد stays احمد', () => {
    expect(stemArabicWord('اتفق')).toBe('اتفق');
    expect(stemArabicWord('احمد')).toBe('احمد');
  });
});

describe('expandArabicToken (synonym groups, fix round 3)', () => {
  it('expands قررنا to the decision group incl. اتفق (the Instinct case)', () => {
    const expanded = expandArabicToken('قررنا');
    expect(expanded).toContain('قرر');
    expect(expanded).toContain('اتفق');
    expect(expanded).toContain('قرار');
    expect(expanded).toContain('تفق');
  });

  it('expands اتفقنا to the same decision group', () => {
    const a = expandArabicToken('اتفقنا');
    const b = expandArabicToken('قررنا');
    expect(new Set(a)).toEqual(new Set(b));
  });

  it('expands نروح/رحنا to the going group (روح/رح/راح/ذهب)', () => {
    expect(expandArabicToken('نروح')).toEqual(expect.arrayContaining(['روح', 'رح', 'راح', 'ذهب']));
    expect(expandArabicToken('رحنا')).toEqual(expect.arrayContaining(['رح', 'روح', 'راح']));
  });

  it('expands المطعم to the food group via its مطعم form', () => {
    expect(expandArabicToken('المطعم')).toEqual(expect.arrayContaining(['مطعم', 'اكل', 'طعام']));
  });

  it('expands جلسنا to the meeting group via جلسه', () => {
    expect(expandArabicToken('جلسنا')).toEqual(expect.arrayContaining(['جلس', 'اجتماع', 'جلسه']));
  });

  it('leaves unrelated tokens alone (stem only, no group)', () => {
    expect(expandArabicToken('سيارة')).toEqual(['سياره']);
    expect(expandArabicToken('meeting')).toEqual(['meeting']);
  });
});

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
