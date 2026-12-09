/**
 * BlablaX — PgMemoryStore retrieval tests (memory ask fix).
 *
 * These tests target the Postgres query itself, not a live database:
 * a fake pool captures the SQL text + bound parameters, so the suite
 * proves the query is built per-token (one ILIKE per distinctive
 * token, OR-joined) instead of matching the whole question as one
 * literal string — the bug that made every natural Arabic question
 * ("شو قررنا؟", "متى الاجتماع؟") return "no evidence" live while
 * the in-memory fallback (per-token) passed its own unit tests.
 */
import type { Pool } from 'pg';
import { PgMemoryStore, memorySearchTokens } from './memory.store';

/** Fake pg Pool: records every query's text + bound params, returns canned rows. */
function makePool(rows: any[] = []) {
  const queries: Array<{ text: string; params: unknown[] }> = [];
  const pool = {
    queries,
    query: async (text: string, params?: unknown[]) => {
      queries.push({ text, params: params ?? [] });
      return { rows };
    },
  };
  return { pool: pool as unknown as Pool, queries };
}

const IMPORT_ROW = {
  id: 'm1',
  import_id: 'imp-1',
  sender_name: 'أحمد',
  content: 'اتفقنا نروح على المطعم يوم الجمعة الساعة سبعة',
  created_at: new Date('2026-12-09T19:00:00Z'),
};

const CONV_ROW = {
  id: 'm9',
  sender_id: 'u1',
  content: 'قررنا الاجتماع يوم الخميس الساعة خمسة المسا',
  created_at: new Date('2026-12-09T17:00:00Z'),
};

describe('memorySearchTokens — stemming + synonym expansion (fix round 3)', () => {
  it('expands "شو قررنا؟" to the decision stem + group, never the raw word', () => {
    const tokens = memorySearchTokens('شو قررنا؟');
    // Stem + whole group: the question phrased with قرر matches a
    // message phrased with اتفق (the Instinct case).
    expect(tokens).toContain('قرر');
    expect(tokens).toContain('اتفق');
    expect(tokens).toContain('قرار');
    expect(tokens).not.toContain('شو');
    expect(tokens).not.toContain('قررنا');
  });

  it('drops dialect pronouns/fillers: "احنا قررنا ايه؟" tokenises like "شو قررنا؟"', () => {
    expect(new Set(memorySearchTokens('احنا قررنا ايه؟'))).toEqual(new Set(memorySearchTokens('شو قررنا؟')));
  });

  it('stems the article: "متى الاجتماع؟" → the meeting group', () => {
    expect(memorySearchTokens('متى الاجتماع؟')).toEqual(
      expect.arrayContaining(['اجتماع', 'لقاء', 'جلسه', 'قعد']),
    );
    expect(memorySearchTokens('متى الاجتماع؟')).not.toContain('الاجتماع');
  });

  it('is still empty for a stop-words-only question', () => {
    expect(memorySearchTokens('شو متى؟')).toEqual([]);
    expect(memorySearchTokens('احنا ايه؟')).toEqual([]);
  });
});

describe('PgMemoryStore.searchImportMessages — per-token retrieval', () => {
  it('tokenises "شو قررنا؟" and binds the قرر stem + its اتفق synonym — never the whole question', async () => {
    const { pool, queries } = makePool([IMPORT_ROW]);
    const store = new PgMemoryStore(pool);
    const res = await store.searchImportMessages('imp-1', 'شو قررنا؟', 8);

    expect(res).toHaveLength(1);
    expect(res[0].content).toMatch(/المطعم/);
    expect(queries).toHaveLength(1);
    const { text, params } = queries[0];
    // "شو" drops by length, "قررنا" stems to "قرر" and expands to the
    // decision group — one ILIKE pair per variant (6), OR-joined.
    // The synonym "اتفق" is what actually matches the seeded row
    // ("اتفقنا نروح على المطعم…"), which the old literal token missed.
    expect(params).toContain('%قرر%');
    expect(params).toContain('%اتفق%');
    expect(params).toContain('اتفق');
    expect(params).not.toContain('%قررنا%');
    expect(params).not.toContain('%شو قررنا%');
    expect(params).not.toContain('شو قررنا');
    expect(params.some((p) => typeof p === 'string' && (p as string).includes('شو'))).toBe(false);
    expect(text).toMatch(/content_normalized ILIKE \$\d+/);
    expect(text).toMatch(/similarity\(content_normalized, \$\d+\) > 0\.3/);
    expect(text).toMatch(/import_id = \$1/);
    expect(params[params.length - 1]).toBe(8); // LIMIT bound last
  });

  it('builds one ILIKE per token variant, OR-joined, for a multi-token question', async () => {
    const { pool, queries } = makePool([IMPORT_ROW]);
    const store = new PgMemoryStore(pool);
    await store.searchImportMessages('imp-1', 'قررنا الاجتماع يوم الخميس', 8);

    expect(queries).toHaveLength(1);
    const { text, params } = queries[0];
    // Tokens, stemmed + expanded: قررنا → 6 (decision group),
    // الاجتماع → 4 (meeting group), يوم → 1, الخميس → 1: 12 clauses.
    // (ILIKE also appears in the matched-count expression, so count
    // the full "(ILIKE … OR similarity …)" filter clauses, not raw ILIKEs.)
    expect((text.match(/\(content_normalized ILIKE \$\d+ OR similarity\(content_normalized, \$\d+\) > 0\.3\)/g) ?? []).length).toBe(12);
    expect((text.match(/similarity\(content_normalized, \$\d+\) > 0\.3/g) ?? []).length).toBe(12);
    expect(text).toMatch(/\)\s*OR\s*\(/); // OR semantics, not AND
    for (const tok of ['قرر', 'اتفق', 'اجتماع', 'يوم', 'خميس']) {
      expect(params).toContain(`%${tok}%`);
    }
    for (const tok of ['قررنا', 'الاجتماع', 'الخميس']) {
      expect(params).not.toContain(`%${tok}%`);
    }
  });

  it('ranks by matched-token count first, then ts_rank, then similarity', async () => {
    const { pool, queries } = makePool([IMPORT_ROW]);
    const store = new PgMemoryStore(pool);
    await store.searchImportMessages('imp-1', 'قررنا الاجتماع', 8);

    const { text } = queries[0];
    const matchedAt = text.indexOf('matched_tokens DESC');
    const tsRankAt = text.indexOf('ts_rank(');
    const simAt = text.indexOf('similarity(content_normalized,', tsRankAt);
    expect(matchedAt).toBeGreaterThan(-1);
    expect(tsRankAt).toBeGreaterThan(matchedAt);
    expect(simAt).toBeGreaterThan(tsRankAt);
  });

  it('a stop-words-only question returns [] without issuing any query', async () => {
    const { pool, queries } = makePool([IMPORT_ROW]);
    const store = new PgMemoryStore(pool);
    await expect(store.searchImportMessages('imp-1', 'شو متى؟', 8)).resolves.toEqual([]);
    await expect(store.searchImportMessages('imp-1', 'وين ليش؟', 8)).resolves.toEqual([]);
    expect(queries).toHaveLength(0);
  });

  it('drops Levantine interrogatives (وين/ليش) so they cannot outrank content tokens', async () => {
    const { pool, queries } = makePool([IMPORT_ROW]);
    const store = new PgMemoryStore(pool);
    await store.searchImportMessages('imp-1', 'وين الاجتماع؟', 8);

    const { params } = queries[0];
    expect(params).toContain('%اجتماع%');
    expect(params.some((p) => typeof p === 'string' && (p as string).includes('وين'))).toBe(false);
  });
});

describe('PgMemoryStore.searchConversationMessages — live-conversation retrieval', () => {
  it('searches the messages table, scoped to the conversation, per-token with OR', async () => {
    const { pool, queries } = makePool([CONV_ROW]);
    const store = new PgMemoryStore(pool);
    const res = await store.searchConversationMessages('c1', 'متى الاجتماع؟', 8);

    expect(res).toHaveLength(1);
    expect(res[0].id).toBe('m9');
    expect(res[0].senderId).toBe('u1');
    expect(res[0].content).toMatch(/الخميس/);
    expect(queries).toHaveLength(1);
    const { text, params } = queries[0];
    expect(text).toMatch(/FROM messages/);
    expect(text).toMatch(/conversation_id = \$1/);
    expect(text).toMatch(/deleted_at IS NULL/); // never ground an answer in a deleted message
    // "متى" is a stop-word: only the الاجتماع stem + meeting group are
    // bound, never the whole question.
    expect(params).toContain('%اجتماع%');
    expect(params.some((p) => typeof p === 'string' && (p as string).includes('متى'))).toBe(false);
    expect((text.match(/\(content_normalized ILIKE \$\d+ OR similarity\(content_normalized, \$\d+\) > 0\.3\)/g) ?? []).length).toBe(4);
    expect(text.indexOf('matched_tokens DESC')).toBeGreaterThan(-1);
  });

  it('a stop-words-only question returns [] without issuing any query', async () => {
    const { pool, queries } = makePool([CONV_ROW]);
    const store = new PgMemoryStore(pool);
    await expect(store.searchConversationMessages('c1', 'متى؟', 8)).resolves.toEqual([]);
    expect(queries).toHaveLength(0);
  });
});
