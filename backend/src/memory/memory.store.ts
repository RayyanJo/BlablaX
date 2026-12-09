/**
 * BlablaX — conversation-memory persistence (plan item 62).
 *
 * Two implementations, same split as the rest of the backend:
 *   - PgMemoryStore — real Postgres (migration 011), used when
 *     DATABASE_URL is set.
 *   - InMemoryMemoryStore — clearly-labelled fallback (data lost on
 *     restart), used in tests and when no DATABASE_URL is set.
 *
 * Search mirrors the existing message search (messages.service /
 * migration 002): Postgres ranks with ts_rank + similarity() over the
 * normalised column; in-memory ranks with an Arabic-normalised
 * substring search. Imported messages are owner-scoped everywhere:
 * every read filters on owner_id, so another user can never see them.
 */
import type { Pool } from 'pg';
import { v4 as uuid } from 'uuid';
import { createHash } from 'crypto';
import { normalizeArabicText, expandArabicToken } from '../messages/arabic-normalize';

export interface MemoryImport {
  id: string;
  ownerId: string;
  title: string;
  messageCount: number;
  createdAt: Date;
}

export interface ImportedMessage {
  id: string;
  importId: string;
  senderName: string;
  content: string;
  createdAt: Date;
}

/** One live-conversation message hit, for ask() grounding. */
export interface ConversationMessageHit {
  id: string;
  senderId: string;
  content: string;
  createdAt: Date;
}

export type DecisionKind = 'decision' | 'appointment';

export interface Decision {
  id: string;
  conversationId: string;
  text: string;
  kind: DecisionKind;
  dueAt?: Date | null;
  messageId?: string | null;
  createdBy: string;
  createdAt: Date;
}

export interface GuestLink {
  id: string;
  conversationId: string;
  /** SHA-256 hex of the token — the raw token is never stored. */
  tokenHash: string;
  expiresAt: Date;
  revokedAt?: Date | null;
  createdBy: string;
  createdAt: Date;
}

export type AiCallKind = 'ask' | 'extract';

/** DI token for the MemoryStore (Pg when DATABASE_URL is set, in-memory otherwise). */
export const MEMORY_STORE = 'MEMORY_STORE';

export interface MemoryStore {
  createImport(ownerId: string, title: string, messages: Array<{ senderName: string; content: string; createdAt: Date }>): Promise<MemoryImport>;
  listImports(ownerId: string): Promise<MemoryImport[]>;
  getImport(id: string): Promise<MemoryImport | undefined>;
  deleteImport(id: string): Promise<boolean>;
  listImportMessages(importId: string, limit: number): Promise<ImportedMessage[]>;
  searchImportMessages(importId: string, query: string, limit: number): Promise<ImportedMessage[]>;
  /** Tokenised search over a live conversation's messages (same per-token shape as searchImportMessages). */
  searchConversationMessages(conversationId: string, question: string, limit: number): Promise<ConversationMessageHit[]>;
  getOptIn(conversationId: string): Promise<boolean>;
  setOptIn(conversationId: string, enabled: boolean): Promise<boolean>;
  listDecisions(conversationId: string): Promise<Decision[]>;
  createDecision(input: { conversationId: string; text: string; kind: DecisionKind; dueAt?: Date | null; messageId?: string | null; createdBy: string }): Promise<Decision>;
  getDecision(id: string): Promise<Decision | undefined>;
  updateDecision(id: string, patch: { text?: string; kind?: DecisionKind; dueAt?: Date | null }): Promise<Decision | undefined>;
  deleteDecision(id: string): Promise<boolean>;
  createGuestLink(input: { conversationId: string; tokenHash: string; expiresAt: Date; createdBy: string }): Promise<GuestLink>;
  findGuestLinkByHash(tokenHash: string): Promise<GuestLink | undefined>;
  getGuestLink(id: string): Promise<GuestLink | undefined>;
  revokeGuestLink(id: string): Promise<boolean>;
  /** Successful AI calls (ask + extract share the cap) by this user today (UTC). */
  countAiCallsToday(userId: string): Promise<number>;
  recordAiCall(userId: string, kind: AiCallKind): Promise<void>;
}

/** SHA-256 hex of a guest token (the only form ever stored / compared). */
export function hashGuestToken(token: string): string {
  return createHash('sha256').update(token).digest('hex');
}

/**
 * Stop-words ignored by the in-memory substring search (and by the
 * spec's stand-in for the live search): without them "the" / "what"
 * would match nearly every message and defeat no-evidence detection.
 *
 * Entries are stored in NORMALISED form (see normalizeArabicText:
 * أإآٱ→ا, ى→ي, ة→ه) because memorySearchTokens checks tokens AFTER
 * normalisation — e.g. the list must hold 'متي' (not 'متى') and 'الي'
 * (not 'الى'/'إلى'), or the entry never matches and the interrogative
 * survives as a token.
 */
export const MEMORY_SEARCH_STOP_WORDS: ReadonlySet<string> = new Set([
  'the', 'is', 'are', 'was', 'were', 'what', 'when', 'where', 'who', 'how', 'why', 'which',
  'a', 'an', 'and', 'or', 'of', 'to', 'in', 'on', 'at', 'for', 'with', 'did', 'do', 'does',
  'can', 'could', 'would', 'should', 'it', 'its', 'this', 'that', 'there', 'here',
  'i', 'you', 'we', 'they', 'he', 'she',
  'ما', 'ماذا', 'متي', 'اين', 'من', 'كيف', 'هل', 'في', 'الي', 'على', 'عن',
  'ان', 'كان', 'يكون', 'هذا', 'هذه', 'ذلك',
  // Levantine / dialect interrogatives ("where / why / what"): with OR
  // semantics a surviving interrogative cannot kill a match, but it
  // would still count toward the matched-token ranking and could push
  // a "وين"-only hit above a real content hit — so drop them here.
  // ('شو' is 2 letters so the length filter drops it anyway; it is
  // listed explicitly so the intent is visible, not accidental.)
  'وين', 'ليش', 'ايش', 'شو', 'شنو', 'فين',
  // Dialect pronouns + fillers (fix round 3): "احنا قررنا ايه" must
  // tokenise to just the content word — "احنا" / "ايه" carry no
  // evidence, and "يعني" / "يلا" are pure filler. All stored
  // normalised (see the header comment above).
  'انا', 'انت', 'انتي', 'احنا', 'انتو', 'هما',
  'يلا', 'يعني', 'ايه', 'ازاي', 'كمان', 'برضو',
  'هاد', 'هيدا', 'هيك', 'كده',
]);

/**
 * Distinctive query tokens: normalised, de-punctuated, stop-words
 * dropped — then light-stemmed and synonym-expanded (arabic-normalize:
 * `expandArabicToken`). "قررنا" becomes its stem "قرر" plus the whole
 * decision group ("قرار"/"اتفق"/"تفق"/"اتفاق"/"حسم"), so a question
 * phrased with "قرر" matches a message phrased with "اتفق" — the
 * Instinct case ("شو قررنا؟" vs "اتفقنا نروح…").
 *
 * Still empty for a stop-words-only question (expansion never invents
 * a token), so the "no evidence" path is unchanged. The Pg query
 * grows one ILIKE/similarity clause per variant (OR-joined, ranked by
 * matched-token count) — a message matching two variants of ONE word
 * ("اتفقنا" contains both "اتفق" and "تفق") counts 2, a small ranking
 * skew toward the synonym-matched hit, which is the hit we want.
 */
export function memorySearchTokens(query: string): string[] {
  const base = normalizeArabicText(query)
    .split(' ')
    .map((t) => t.replace(/[^\p{L}\p{N}]+/gu, ''))
    .filter((t) => t.length > 2 && !MEMORY_SEARCH_STOP_WORDS.has(t));
  const expanded = new Set<string>();
  for (const token of base) {
    for (const variant of expandArabicToken(token)) expanded.add(variant);
  }
  return [...expanded];
}

/**
 * Per-token search SQL over a `content_normalized` column.
 *
 * Why per-token: a natural question ("شو قررنا؟", "متى الاجتماع؟")
 * never appears verbatim in a message, and trigram similarity of a
 * short whole question against a long message dilutes below 0.3 — so
 * matching the whole question as one unit returns nothing even when
 * the answer is in the conversation. Tokenising (memorySearchTokens:
 * interrogatives dropped, length > 2) and OR-ing one
 * `(ILIKE '%tok%' OR similarity > 0.3)` clause per token fixes it:
 * an extra interrogative token can no longer kill the match, and the
 * ranking counts how many tokens each row matched.
 *
 * The caller supplies `firstParam` (the next free $n) and prepends
 * its own leading params; the returned `values` are bound in $ order,
 * with the joined-tokens string last (used by ts_rank / similarity in
 * the ORDER BY). The query still touches `content_normalized`,
 * `similarity()` and `ts_rank`, so it fails loudly when migrations
 * 002/011 have not been applied — never a silent fallback.
 */
function buildTokenSearch(tokens: string[], firstParam: number): {
  where: string;
  matchedExpr: string;
  tsParam: string;
  values: unknown[];
} {
  const conds: string[] = [];
  const counts: string[] = [];
  const values: unknown[] = [];
  let n = firstParam;
  for (const tok of tokens) {
    const ilikeParam = n++;
    const simParam = n++;
    values.push(`%${tok}%`, tok);
    conds.push(`(content_normalized ILIKE $${ilikeParam} OR similarity(content_normalized, $${simParam}) > 0.3)`);
    counts.push(`(CASE WHEN content_normalized ILIKE $${ilikeParam} THEN 1 ELSE 0 END)`);
  }
  const tsParam = n;
  values.push(tokens.join(' '));
  return { where: conds.join(' OR '), matchedExpr: counts.join(' + '), tsParam: `$${tsParam}`, values };
}

/* ------------------------------- Pg ------------------------------- */

function toImport(row: any): MemoryImport {
  return { id: row.id, ownerId: row.owner_id, title: row.title, messageCount: Number(row.message_count), createdAt: row.created_at };
}
function toImportedMessage(row: any): ImportedMessage {
  return { id: row.id, importId: row.import_id, senderName: row.sender_name, content: row.content, createdAt: row.created_at };
}
function toDecision(row: any): Decision {
  return { id: row.id, conversationId: row.conversation_id, text: row.text, kind: row.kind, dueAt: row.due_at ?? null, messageId: row.message_id ?? null, createdBy: row.created_by, createdAt: row.created_at };
}
function toGuestLink(row: any): GuestLink {
  return { id: row.id, conversationId: row.conversation_id, tokenHash: row.token_hash, expiresAt: row.expires_at, revokedAt: row.revoked_at ?? null, createdBy: row.created_by, createdAt: row.created_at };
}

export class PgMemoryStore implements MemoryStore {
  constructor(private readonly pool: Pool) {}

  async createImport(ownerId: string, title: string, messages: Array<{ senderName: string; content: string; createdAt: Date }>): Promise<MemoryImport> {
    const client = await this.pool.connect();
    try {
      await client.query('BEGIN');
      const { rows } = await client.query(
        'INSERT INTO memory_imports (owner_id, title, message_count) VALUES ($1, $2, $3) RETURNING *',
        [ownerId, title, messages.length],
      );
      const imp = toImport(rows[0]);
      for (let i = 0; i < messages.length; i++) {
        const m = messages[i];
        await client.query(
          'INSERT INTO memory_import_messages (import_id, sender_name, content, created_at, seq) VALUES ($1, $2, $3, $4, $5)',
          [imp.id, m.senderName, m.content, m.createdAt, i],
        );
      }
      await client.query('COMMIT');
      return imp;
    } catch (err) {
      await client.query('ROLLBACK').catch(() => undefined);
      throw err;
    } finally {
      client.release();
    }
  }

  async listImports(ownerId: string): Promise<MemoryImport[]> {
    const { rows } = await this.pool.query('SELECT * FROM memory_imports WHERE owner_id = $1 ORDER BY created_at DESC', [ownerId]);
    return rows.map(toImport);
  }

  async getImport(id: string): Promise<MemoryImport | undefined> {
    const { rows } = await this.pool.query('SELECT * FROM memory_imports WHERE id = $1', [id]);
    return rows[0] ? toImport(rows[0]) : undefined;
  }

  async deleteImport(id: string): Promise<boolean> {
    // Messages cascade (ON DELETE CASCADE in 011).
    const { rowCount } = await this.pool.query('DELETE FROM memory_imports WHERE id = $1', [id]);
    return (rowCount ?? 0) > 0;
  }

  async listImportMessages(importId: string, limit: number): Promise<ImportedMessage[]> {
    const { rows } = await this.pool.query(
      'SELECT * FROM memory_import_messages WHERE import_id = $1 ORDER BY seq ASC LIMIT $2',
      [importId, limit],
    );
    return rows.map(toImportedMessage);
  }

  async searchImportMessages(importId: string, query: string, limit: number): Promise<ImportedMessage[]> {
    const tokens = memorySearchTokens(query);
    // No distinctive token (stop-words only): there is nothing to
    // match, so the honest answer is "no evidence" — no query, no
    // model call, no quota spent.
    if (tokens.length === 0) return [];
    // Per-token OR search (see buildTokenSearch): the whole-question
    // shape matched nothing for natural questions, because no message
    // contains the question verbatim and whole-question trigram
    // similarity dilutes below 0.3. Ranked by matched-token count,
    // then ts_rank, then similarity. Still fails loudly when 002/011
    // have not been applied — never a silent ILIKE fallback.
    const s = buildTokenSearch(tokens, 2);
    const { rows } = await this.pool.query(
      `SELECT *, ${s.matchedExpr} AS matched_tokens FROM memory_import_messages
        WHERE import_id = $1
          AND (${s.where})
        ORDER BY
          matched_tokens DESC,
          ts_rank(to_tsvector('simple', COALESCE(content_normalized, '')), plainto_tsquery('simple', ${s.tsParam})) DESC,
          similarity(content_normalized, ${s.tsParam}) DESC,
          created_at DESC
        LIMIT $${2 + s.values.length}`,
      [importId, ...s.values, limit],
    );
    return rows.map(toImportedMessage);
  }

  async searchConversationMessages(conversationId: string, question: string, limit: number): Promise<ConversationMessageHit[]> {
    const tokens = memorySearchTokens(question);
    if (tokens.length === 0) return [];
    // Same per-token OR shape as searchImportMessages, on the live
    // messages table (content_normalized from migration 002), scoped
    // to this conversation. Deleted messages never ground an answer.
    const s = buildTokenSearch(tokens, 2);
    const { rows } = await this.pool.query(
      `SELECT id, sender_id, content, created_at, ${s.matchedExpr} AS matched_tokens FROM messages
        WHERE conversation_id = $1
          AND deleted_at IS NULL
          AND (${s.where})
        ORDER BY
          matched_tokens DESC,
          ts_rank(to_tsvector('simple', COALESCE(content_normalized, '')), plainto_tsquery('simple', ${s.tsParam})) DESC,
          similarity(content_normalized, ${s.tsParam}) DESC,
          created_at DESC
        LIMIT $${2 + s.values.length}`,
      [conversationId, ...s.values, limit],
    );
    return rows.map((r: any) => ({ id: r.id, senderId: r.sender_id, content: r.content, createdAt: r.created_at }));
  }

  async getOptIn(conversationId: string): Promise<boolean> {
    const { rows } = await this.pool.query('SELECT enabled FROM conversation_memory_opt_in WHERE conversation_id = $1', [conversationId]);
    return rows[0]?.enabled ?? false;
  }

  async setOptIn(conversationId: string, enabled: boolean): Promise<boolean> {
    const { rows } = await this.pool.query(
      `INSERT INTO conversation_memory_opt_in (conversation_id, enabled, updated_at) VALUES ($1, $2, now())
       ON CONFLICT (conversation_id) DO UPDATE SET enabled = EXCLUDED.enabled, updated_at = now() RETURNING enabled`,
      [conversationId, enabled],
    );
    return rows[0].enabled;
  }

  async listDecisions(conversationId: string): Promise<Decision[]> {
    const { rows } = await this.pool.query(
      'SELECT * FROM memory_decisions WHERE conversation_id = $1 ORDER BY created_at ASC',
      [conversationId],
    );
    return rows.map(toDecision);
  }

  async createDecision(input: { conversationId: string; text: string; kind: DecisionKind; dueAt?: Date | null; messageId?: string | null; createdBy: string }): Promise<Decision> {
    const { rows } = await this.pool.query(
      'INSERT INTO memory_decisions (conversation_id, text, kind, due_at, message_id, created_by) VALUES ($1, $2, $3, $4, $5, $6) RETURNING *',
      [input.conversationId, input.text, input.kind, input.dueAt ?? null, input.messageId ?? null, input.createdBy],
    );
    return toDecision(rows[0]);
  }

  async getDecision(id: string): Promise<Decision | undefined> {
    const { rows } = await this.pool.query('SELECT * FROM memory_decisions WHERE id = $1', [id]);
    return rows[0] ? toDecision(rows[0]) : undefined;
  }

  async updateDecision(id: string, patch: { text?: string; kind?: DecisionKind; dueAt?: Date | null }): Promise<Decision | undefined> {
    const sets: string[] = [];
    const vals: unknown[] = [];
    if (patch.text !== undefined) { vals.push(patch.text); sets.push(`text = $${vals.length}`); }
    if (patch.kind !== undefined) { vals.push(patch.kind); sets.push(`kind = $${vals.length}`); }
    if (patch.dueAt !== undefined) { vals.push(patch.dueAt); sets.push(`due_at = $${vals.length}`); }
    if (sets.length === 0) return this.getDecision(id);
    vals.push(id);
    const { rows } = await this.pool.query(
      `UPDATE memory_decisions SET ${sets.join(', ')}, updated_at = now() WHERE id = $${vals.length} RETURNING *`,
      vals,
    );
    return rows[0] ? toDecision(rows[0]) : undefined;
  }

  async deleteDecision(id: string): Promise<boolean> {
    const { rowCount } = await this.pool.query('DELETE FROM memory_decisions WHERE id = $1', [id]);
    return (rowCount ?? 0) > 0;
  }

  async createGuestLink(input: { conversationId: string; tokenHash: string; expiresAt: Date; createdBy: string }): Promise<GuestLink> {
    const { rows } = await this.pool.query(
      'INSERT INTO memory_guest_links (conversation_id, token_hash, expires_at, created_by) VALUES ($1, $2, $3, $4) RETURNING *',
      [input.conversationId, input.tokenHash, input.expiresAt, input.createdBy],
    );
    return toGuestLink(rows[0]);
  }

  async findGuestLinkByHash(tokenHash: string): Promise<GuestLink | undefined> {
    const { rows } = await this.pool.query('SELECT * FROM memory_guest_links WHERE token_hash = $1', [tokenHash]);
    return rows[0] ? toGuestLink(rows[0]) : undefined;
  }

  async getGuestLink(id: string): Promise<GuestLink | undefined> {
    const { rows } = await this.pool.query('SELECT * FROM memory_guest_links WHERE id = $1', [id]);
    return rows[0] ? toGuestLink(rows[0]) : undefined;
  }

  async revokeGuestLink(id: string): Promise<boolean> {
    const { rowCount } = await this.pool.query(
      'UPDATE memory_guest_links SET revoked_at = now() WHERE id = $1 AND revoked_at IS NULL',
      [id],
    );
    return (rowCount ?? 0) > 0;
  }

  async countAiCallsToday(userId: string): Promise<number> {
    const { rows } = await this.pool.query(
      "SELECT COUNT(*)::int AS n FROM memory_ai_usage WHERE user_id = $1 AND day = CURRENT_DATE",
      [userId],
    );
    return rows[0].n;
  }

  async recordAiCall(userId: string, kind: AiCallKind): Promise<void> {
    await this.pool.query(
      'INSERT INTO memory_ai_usage (user_id, kind, day) VALUES ($1, $2, CURRENT_DATE)',
      [userId, kind],
    );
  }
}

/* ---------------------------- In-memory ---------------------------- */

export class InMemoryMemoryStore implements MemoryStore {
  private readonly imports = new Map<string, MemoryImport>();
  private readonly messages = new Map<string, ImportedMessage[]>(); // by importId
  private readonly optIns = new Map<string, boolean>();
  private readonly decisions = new Map<string, Decision>();
  private readonly guestLinks = new Map<string, GuestLink>();
  private readonly aiCalls: Array<{ userId: string; kind: AiCallKind; day: string }> = [];

  private today(): string {
    return new Date().toISOString().slice(0, 10);
  }

  async createImport(ownerId: string, title: string, messages: Array<{ senderName: string; content: string; createdAt: Date }>): Promise<MemoryImport> {
    const imp: MemoryImport = { id: uuid(), ownerId, title, messageCount: messages.length, createdAt: new Date() };
    this.imports.set(imp.id, imp);
    this.messages.set(
      imp.id,
      messages.map((m) => ({ id: uuid(), importId: imp.id, senderName: m.senderName, content: m.content, createdAt: m.createdAt })),
    );
    return imp;
  }

  async listImports(ownerId: string): Promise<MemoryImport[]> {
    return [...this.imports.values()]
      .filter((i) => i.ownerId === ownerId)
      .sort((a, b) => b.createdAt.getTime() - a.createdAt.getTime());
  }

  async getImport(id: string): Promise<MemoryImport | undefined> {
    return this.imports.get(id);
  }

  async deleteImport(id: string): Promise<boolean> {
    const existed = this.imports.delete(id);
    this.messages.delete(id);
    return existed;
  }

  async listImportMessages(importId: string, limit: number): Promise<ImportedMessage[]> {
    return (this.messages.get(importId) ?? []).slice(0, limit);
  }

  async searchImportMessages(importId: string, query: string, limit: number): Promise<ImportedMessage[]> {
    const q = normalizeArabicText(query);
    if (!q) return [];
    // Substring fallback, same as the in-memory message search: rank by
    // HOW MANY distinctive query tokens match (stop-words dropped, so
    // "the" / "what" cannot match every message), newest first within
    // a tier.
    const tokens = memorySearchTokens(query);
    const rows = this.messages.get(importId) ?? [];
    const scored = rows
      .map((m) => {
        const n = normalizeArabicText(m.content);
        if (tokens.length > 0 && n.includes(q)) return { m, score: tokens.length + 1 };
        const hits = tokens.filter((t) => n.includes(t)).length;
        return { m, score: hits };
      })
      .filter((s) => s.score > 0)
      .sort((a, b) => b.score - a.score || b.m.createdAt.getTime() - a.m.createdAt.getTime());
    return scored.slice(0, limit).map((s) => s.m);
  }

  async searchConversationMessages(_conversationId: string, _question: string, _limit: number): Promise<ConversationMessageHit[]> {
    // The in-memory store holds only imported messages, never live
    // conversation rows — there is nothing to search here. Tests cover
    // the live path with a mock store; production uses PgMemoryStore.
    return [];
  }

  async getOptIn(conversationId: string): Promise<boolean> {
    return this.optIns.get(conversationId) ?? false;
  }

  async setOptIn(conversationId: string, enabled: boolean): Promise<boolean> {
    this.optIns.set(conversationId, enabled);
    return enabled;
  }

  async listDecisions(conversationId: string): Promise<Decision[]> {
    return [...this.decisions.values()]
      .filter((d) => d.conversationId === conversationId)
      .sort((a, b) => a.createdAt.getTime() - b.createdAt.getTime());
  }

  async createDecision(input: { conversationId: string; text: string; kind: DecisionKind; dueAt?: Date | null; messageId?: string | null; createdBy: string }): Promise<Decision> {
    const d: Decision = { id: uuid(), conversationId: input.conversationId, text: input.text, kind: input.kind, dueAt: input.dueAt ?? null, messageId: input.messageId ?? null, createdBy: input.createdBy, createdAt: new Date() };
    this.decisions.set(d.id, d);
    return d;
  }

  async getDecision(id: string): Promise<Decision | undefined> {
    return this.decisions.get(id);
  }

  async updateDecision(id: string, patch: { text?: string; kind?: DecisionKind; dueAt?: Date | null }): Promise<Decision | undefined> {
    const d = this.decisions.get(id);
    if (!d) return undefined;
    if (patch.text !== undefined) d.text = patch.text;
    if (patch.kind !== undefined) d.kind = patch.kind;
    if (patch.dueAt !== undefined) d.dueAt = patch.dueAt;
    return d;
  }

  async deleteDecision(id: string): Promise<boolean> {
    return this.decisions.delete(id);
  }

  async createGuestLink(input: { conversationId: string; tokenHash: string; expiresAt: Date; createdBy: string }): Promise<GuestLink> {
    const link: GuestLink = { id: uuid(), conversationId: input.conversationId, tokenHash: input.tokenHash, expiresAt: input.expiresAt, revokedAt: null, createdBy: input.createdBy, createdAt: new Date() };
    this.guestLinks.set(link.id, link);
    return link;
  }

  async findGuestLinkByHash(tokenHash: string): Promise<GuestLink | undefined> {
    return [...this.guestLinks.values()].find((l) => l.tokenHash === tokenHash);
  }

  async getGuestLink(id: string): Promise<GuestLink | undefined> {
    return this.guestLinks.get(id);
  }

  async revokeGuestLink(id: string): Promise<boolean> {
    const link = this.guestLinks.get(id);
    if (!link || link.revokedAt) return false;
    link.revokedAt = new Date();
    return true;
  }

  async countAiCallsToday(userId: string): Promise<number> {
    const day = this.today();
    return this.aiCalls.filter((c) => c.userId === userId && c.day === day).length;
  }

  async recordAiCall(userId: string, kind: AiCallKind): Promise<void> {
    this.aiCalls.push({ userId, kind, day: this.today() });
  }
}
