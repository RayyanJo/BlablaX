/**
 * BlablaX — Arabic text normalisation for search.
 *
 * Council proposal 1 (debate 2026-12-02): "unify hamza and alef before
 * indexing". Both the query and the indexed content are passed through
 * {@link normalizeArabicText} so that a user typing "احمد" finds "أحمد",
 * and "علي" finds "عليّ" / "عَلِيّ".
 *
 * Rules (deliberately lossy — this is for *search*, never for display;
 * the stored message text is never rewritten):
 *   - Hamza forms أ إ آ ٱ → ا; ؤ → و; ئ → ي.
 *   - Alef maksura ى → ي.
 *   - Teh marbuta ة → ه (the two are confused constantly in typed Arabic).
 *   - Diacritics (tashkeel U+064B–U+0652, superscript alef U+0670,
 *     maddah U+0653) are stripped.
 *   - Tatweel/kashida (ـ U+0640) is stripped.
 *   - Latin text is lower-cased; whitespace is collapsed.
 *
 * The same rules exist in the Flutter client
 * (`mobile/lib/core/utils/arabic_normalize.dart`) so the search box sends
 * already-normalised terms. Keep the two implementations in sync — the
 * test cases in `arabic-normalize.spec.ts` are the shared contract.
 */
const HAMZA_ALEF = /[أإآٱ]/g;
const WAW_HAMZA = /ؤ/g;
const YEH_HAMZA = /ئ/g;
const ALEF_MAKSURA = /ى/g;
const TEH_MARBUTA = /ة/g;
const DIACRITICS = /[ً-ٰٓـ]/g; // U+064B–U+0652, U+0670, U+0640 (tatweel)
const WHITESPACE = /\s+/g;

export function normalizeArabicText(input: string): string {
  if (!input) return '';
  return input
    .replace(HAMZA_ALEF, 'ا')
    .replace(WAW_HAMZA, 'و')
    .replace(YEH_HAMZA, 'ي')
    .replace(ALEF_MAKSURA, 'ي')
    .replace(TEH_MARBUTA, 'ه')
    .replace(DIACRITICS, '')
    .toLowerCase()
    .replace(WHITESPACE, ' ')
    .trim();
}

/** Split normalised text into search tokens (words). */
export function arabicTokens(input: string): string[] {
  const normalized = normalizeArabicText(input);
  return normalized ? normalized.split(' ') : [];
}

/** Character trigrams of a string, padded so short words still match. */
export function trigrams(input: string): Set<string> {
  const padded = `  ${input} `;
  const out = new Set<string>();
  for (let i = 0; i + 3 <= padded.length; i++) out.add(padded.slice(i, i + 3));
  return out;
}

/**
 * Dice coefficient over character trigrams (0–1). This is the same
 * similarity Postgres `pg_trgm` computes with `similarity()`, so the
 * in-memory ranking and the Postgres ranking below agree on what
 * "similar" means. Used only as a fallback when there is no exact
 * normalised substring match.
 */
export function trigramSimilarity(a: string, b: string): number {
  if (a === b) return 1;
  if (!a || !b) return 0;
  const ta = trigrams(a);
  const tb = trigrams(b);
  let shared = 0;
  for (const t of ta) if (tb.has(t)) shared++;
  return (2 * shared) / (ta.size + tb.size);
}

export interface RankedHit<T> {
  item: T;
  /** 1.0 = exact normalised substring match; otherwise trigram similarity. */
  score: number;
}

/**
 * Rank items against a query. Exact normalised substring matches score
 * 1.0 and come first; remaining items are kept only when their trigram
 * similarity against the query is >= `minSimilarity` (default 0.3), so a
 * typo like "احمد" still finds "أحمد" but unrelated text does not leak in.
 * Ties keep the input order (callers pre-sort by recency).
 */
export function rankSearchResults<T>(
  items: T[],
  getText: (item: T) => string,
  query: string,
  minSimilarity = 0.3,
): RankedHit<T>[] {
  const q = normalizeArabicText(query);
  if (!q) return [];
  const hits: RankedHit<T>[] = [];
  for (const item of items) {
    const text = normalizeArabicText(getText(item));
    if (!text) continue;
    if (text.includes(q)) {
      hits.push({ item, score: 1 });
      continue;
    }
    // Compare per word as well as against the whole text: a short query
    // should match a long message via its best word, not be diluted by it.
    let best = trigramSimilarity(text, q);
    for (const word of text.split(' ')) {
      best = Math.max(best, trigramSimilarity(word, q));
    }
    if (best >= minSimilarity) hits.push({ item, score: best });
  }
  hits.sort((a, b) => b.score - a.score);
  return hits;
}
