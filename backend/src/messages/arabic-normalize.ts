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

/**
 * Light Arabic stemmer for search (fix round 3, 2026-12-09 — Instinct:
 * "ask your conversation" missed when the question was phrased with
 * "قررنا" and the message with "اتفقنا").
 *
 * Edge-affix stripping ONLY — no internal-letter changes — because the
 * index side is NOT stemmed: the query stem is matched by substring
 * (ILIKE / rankSearchResults) against the normalised message text, so
 * the stem must stay a contiguous substring of the original word
 * ("اتفقنا" contains "تفق", "قررنا" contains "قرر"). Stripping an
 * inner alef would break that ("اتفاق" does not contain "تفق").
 *
 *   - Suffixes, longest first, looped until stable: pronoun suffixes
 *     (نا/ها/هم/هن/كم/كن — may leave a 2-letter stem: "رحنا" → "رح")
 *     and plural/verb suffixes (ات/ون/ين/وا — must leave ≥ 3 letters,
 *     so "مكان" is NOT cut to "مك" and "بنت" is NOT cut to "بن"),
 *     then single-letter suffixes (ك/ي/ت — must leave ≥ 3 letters).
 *     The single-letter ن is NOT stripped: it would cut "مكان" to
 *     "مكا".
 *     The final ه (ته مربوطة, already normalised from ة) is NOT
 *     stripped: "مدرسة" → "مدرس" would conflate the school with a
 *     (male) teacher, and group lookup below needs the ة-form.
 *   - Prefixes, longest first, looped until stable: article forms
 *     (وال/بال/فال/كال/لل/ال) then single letters (و/ف/ب/ل) then verb
 *     prefixes (ست/ي/ت/ن/م — "نروح" → "روح", "متفقين" → "تفق").
 *     The single-letter س (future marker) is NOT stripped: it would
 *     cut "سيارة" to "اره". The prefix ا is deliberately NOT stripped: it is part of the
 *     افتعال pattern ("اتفق", "اجتماع") and of names ("احمد") — the
 *     synonym groups below unify those forms instead.
 *   - Words of ≤ 3 letters are returned as-is (nothing safe to strip).
 *
 * Deliberately lossy and recall-biased: over-stemming ("سعيد" → "عيد",
 * "مطعم" → "طعم") can only broaden matches, never lose a true one —
 * the ranking (matched-token count, then recency) still puts the best
 * hit first. This is NOT a real morphological analyser: irregular
 * verbs ("راح" vs "روح"), broken plurals and true synonyms are handled
 * by the small synonym groups below, and anything beyond that needs
 * embeddings (see the round-3 report — next-round design).
 */
const ARABIC_SUFFIX_PRONOUN = ['نا', 'ها', 'هم', 'هن', 'كم', 'كن'];
const ARABIC_SUFFIX_MULTI = ['ات', 'ون', 'ين', 'وا'];
const ARABIC_SUFFIX_SINGLE = ['ك', 'ي', 'ت'];
const ARABIC_PREFIX_MULTI = ['وال', 'بال', 'فال', 'كال', 'لل', 'ال'];
const ARABIC_PREFIX_SINGLE = ['و', 'ف', 'ب', 'ل'];
const ARABIC_PREFIX_VERB = ['ست', 'ي', 'ت', 'ن', 'م'];

export function stemArabicWord(word: string): string {
  const forms = arabicStemForms(word);
  return forms[forms.length - 1];
}

/**
 * Every form of a word along the stripping path: the normalised word,
 * then the form after each affix stripped ("المطعم" → "مطعم" → "طعم",
 * "متفقين" → "متفق" → "تفق"). `expandArabicToken` tests synonym-group
 * membership against ALL of them, so a word whose final stem left its
 * group ("طعم" is not in the food group — "مطعم" is) still expands.
 */
export function arabicStemForms(word: string): string[] {
  const forms: string[] = [];
  let w = normalizeArabicText(word);
  if (!w) return forms;
  forms.push(w);
  if (w.length <= 3) return forms;
  // Suffixes first (a pronoun suffix can hide a verb suffix: "قررناها").
  let changed = true;
  while (changed) {
    changed = false;
    for (const suf of ARABIC_SUFFIX_PRONOUN) {
      if (w.endsWith(suf) && w.length - suf.length >= 2) {
        w = w.slice(0, -suf.length);
        forms.push(w);
        changed = true;
        break;
      }
    }
    if (!changed) {
      for (const suf of ARABIC_SUFFIX_MULTI) {
        if (w.endsWith(suf) && w.length - suf.length >= 3) {
          w = w.slice(0, -suf.length);
          forms.push(w);
          changed = true;
          break;
        }
      }
    }
    if (!changed) {
      for (const suf of ARABIC_SUFFIX_SINGLE) {
        if (w.endsWith(suf) && w.length - 1 >= 3) {
          w = w.slice(0, -1);
          forms.push(w);
          changed = true;
          break;
        }
      }
    }
  }
  // Then prefixes, looped ("فالمطعم" → "المطعم" → "مطعم").
  changed = true;
  while (changed) {
    changed = false;
    for (const pre of [...ARABIC_PREFIX_MULTI, ...ARABIC_PREFIX_SINGLE, ...ARABIC_PREFIX_VERB]) {
      if (!w.startsWith(pre) || w.length - pre.length < 3) continue;
      // 'م' is a participle marker only before ت ("متفق" → "تفق");
      // anywhere else it is part of the word ("مكان" → "كان" would
      // turn a place into the verb "was" and match everywhere).
      if (pre === 'م' && w[1] !== 'ت') continue;
      w = w.slice(pre.length);
      forms.push(w);
      changed = true;
      break;
    }
  }
  return forms;
}

/**
 * Small hand-built synonym groups (canonical → member stems, all in
 * normalised form). A question token whose stem is a member expands to
 * the whole group, so the phrasing of the question no longer has to
 * match the phrasing of the message: "شو قررنا؟" (قررنا → قرر → the
 * قرار group) matches a message that says "اتفقنا نروح…".
 *
 * Starter list only — the common decision / going / meeting /
 * appointment / food verbs of a chat. Growing this list is cheap but
 * manual; the real fix is semantic (embeddings), not a bigger list.
 */
export const ARABIC_SYNONYM_GROUPS: Readonly<Record<string, readonly string[]>> = {
  // Deciding / agreeing — the Instinct case.
  قرار: ['قرر', 'اتفق', 'تفق', 'اتفاق', 'حسم', 'قرار'],
  // Going / leaving (dialect variants): نروح / رحنا / راح / ذهبنا.
  روح: ['روح', 'رح', 'راح', 'ذهب', 'مشي'],
  // Meeting / gathering.
  اجتماع: ['اجتماع', 'لقاء', 'جلسه', 'قعد'],
  // Appointment / date.
  موعد: ['موعد', 'ميعاد'],
  // Eating / food.
  اكل: ['اكل', 'طعام', 'مطعم', 'عشا', 'غدا', 'فطور'],
};

/**
 * Expand one query token to its stem plus its synonym group (if any),
 * de-duplicated, stem first. Group membership is tested against every
 * form on the stripping path (see `arabicStemForms`): a stem that lost
 * a pronoun suffix may be the ة-form of a group member ("جلسنا" →
 * "جلس" → member "جلسه"), so the lookup also tries each form + "ه".
 */
export function expandArabicToken(token: string): string[] {
  const forms = arabicStemForms(token);
  const stem = forms[forms.length - 1] ?? '';
  const out = new Set<string>();
  if (stem) out.add(stem);
  const candidates = new Set<string>();
  for (const f of forms) {
    candidates.add(f);
    if (!f.endsWith('ه')) candidates.add(`${f}ه`);
  }
  for (const [canonical, members] of Object.entries(ARABIC_SYNONYM_GROUPS)) {
    if ([...candidates].some((c) => members.includes(c))) {
      out.add(canonical);
      for (const m of members) out.add(m);
      break;
    }
  }
  return [...out];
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
