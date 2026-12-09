/**
 * BlablaX — conversation-memory service (plan item 62).
 *
 *   - WhatsApp import: parse → store owner-private → list / delete.
 *   - Ask your conversation: FTS top-K retrieval → Groq via
 *     AiGatewayService.chatFreeTier → answer grounded ONLY in the
 *     retrieved messages, every claim cited by message number. No
 *     evidence → an honest "no evidence" answer, no gateway call, no
 *     quota spent.
 *   - Live conversations: same path behind per-conversation opt-in
 *     (default OFF) + membership check (ConversationsService.get with
 *     viewer). The reply carries an `aiReadNotice` so the client can
 *     show the conversation is being read by AI.
 *   - Decisions board: on-demand extraction (gateway, JSON) + manual
 *     CRUD, members only.
 *   - Guest links: random unguessable token, SHA-256 stored, 7-day
 *     default expiry, revocable, read-only page, rate-limited.
 *
 * CONTROLS: one shared strict daily cap per user (default 20
 * successful AI calls/day — ask + extract together), counted on
 * SUCCESS only. No E2EE claim is made anywhere: conversations the AI
 * reads are NOT end-to-end encrypted (real E2EE has not shipped).
 */
import { BadRequestException, ForbiddenException, HttpException, HttpStatus, Injectable, Logger, NotFoundException, Optional, Inject } from '@nestjs/common';
import { randomBytes } from 'crypto';
import { parseWhatsAppExport, titleFromFileName, WhatsAppParseError } from './whatsapp-parser';
import { Decision, DecisionKind, GuestLink, MemoryImport, MemoryStore, MEMORY_STORE, hashGuestToken, ImportedMessage } from './memory.store';
import { ConversationsService } from '../conversations/conversations.service';
import { MessagesService } from '../messages/messages.service';
import { AiGatewayService } from '../ai/ai-gateway.service';
import { USER_REPOSITORY, UserRepository } from '../database/repositories';

/** Strict daily cap for ask + extract together (env MEMORY_DAILY_AI_LIMIT). */
export const MEMORY_DAILY_AI_LIMIT_DEFAULT = 20;
export function memoryDailyAiLimit(): number {
  const raw = Number(process.env.MEMORY_DAILY_AI_LIMIT ?? MEMORY_DAILY_AI_LIMIT_DEFAULT);
  return Number.isFinite(raw) && raw > 0 ? Math.floor(raw) : MEMORY_DAILY_AI_LIMIT_DEFAULT;
}

/** How many retrieved messages ground one answer / extraction. */
export const MEMORY_RETRIEVAL_TOP_K = 8;
/** Messages handed to the decisions extractor. */
export const MEMORY_EXTRACT_WINDOW = 50;
/** Max import file size (10 MB — a text export is far smaller). */
export const MEMORY_IMPORT_MAX_BYTES = 10 * 1024 * 1024;
/** Guest link: default 7 days, clamped to 1–90. */
export const GUEST_LINK_DEFAULT_DAYS = 7;
export const GUEST_LINK_MAX_DAYS = 90;
/** Guest page: 30 requests / minute per IP (in-memory bucket). */
export const GUEST_RATE_LIMIT_PER_MINUTE = 30;

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export interface AskCitation {
  messageId: string;
  snippet: string;
  senderName: string;
  createdAt: Date;
}

export interface AskResult {
  answer: string;
  citations: AskCitation[];
  /** Present for live conversations: the client shows this notice. */
  aiReadNotice?: string;
  source: 'import' | 'conversation';
}

export interface GuestPageData {
  title: string;
  messages: Array<{ senderName: string; content: string; createdAt: Date }>;
  decisions: Decision[];
}

function snippetOf(content: string): string {
  const flat = content.replace(/\s+/g, ' ').trim();
  return flat.length > 200 ? `${flat.slice(0, 200)}…` : flat;
}

/** Summary-style questions ("summarise this chat") need recency context, not just keyword hits. */
export function isSummaryQuestion(question: string): boolean {
  return /summar|summarize|summary|overview|recap|لخص|ملخص|خلاصة|نبذة|ماذا (حدث|جرى|تم|دار)|what (happened|was discussed|did we)/i.test(question);
}

@Injectable()
export class MemoryService {
  private readonly logger = new Logger(MemoryService.name);
  /** Guest-page rate-limit buckets: key (IP) -> request timestamps. */
  private readonly guestHits = new Map<string, number[]>();

  constructor(
    @Inject(MEMORY_STORE) private readonly store: MemoryStore,
    @Optional() private readonly convs?: ConversationsService,
    @Optional() private readonly messages?: MessagesService,
    @Optional() private readonly gateway?: AiGatewayService,
    @Optional() @Inject(USER_REPOSITORY) private readonly users?: UserRepository,
  ) {}

  /* ------------------------------ import ------------------------------ */

  async importWhatsApp(userId: string, file: { buffer: Buffer; originalname: string }, confirmRights: boolean): Promise<{ importId: string; messageCount: number; participants: string[] }> {
    if (confirmRights !== true) {
      throw new BadRequestException('confirmRights=true is required: confirm you have the right to import these messages.');
    }
    if (!file?.buffer || file.buffer.length === 0) {
      throw new BadRequestException('No file uploaded (field name: "file"). Upload a WhatsApp .txt chat export.');
    }
    if (file.buffer.length > MEMORY_IMPORT_MAX_BYTES) {
      throw new BadRequestException('File too large (max 10 MB). Export the chat without media to keep the .txt small.');
    }
    let parsed;
    try {
      parsed = parseWhatsAppExport(file.buffer.toString('utf8'));
    } catch (err) {
      if (err instanceof WhatsAppParseError) throw new BadRequestException(err.message);
      throw err;
    }
    const title = titleFromFileName(file.originalname || 'WhatsApp import');
    const imp: MemoryImport = await this.store.createImport(userId, title, parsed.messages);
    return { importId: imp.id, messageCount: imp.messageCount, participants: parsed.participants };
  }

  async listImports(userId: string): Promise<Array<{ id: string; title: string; messageCount: number; createdAt: Date }>> {
    const rows = await this.store.listImports(userId);
    return rows.map((r) => ({ id: r.id, title: r.title, messageCount: r.messageCount, createdAt: r.createdAt }));
  }

  /** Owner-only; a missing import or one owned by someone else is a 404 (never leaks existence). */
  async deleteImport(userId: string, importId: string): Promise<{ deleted: boolean }> {
    const imp = await this.requireOwnedImport(userId, importId);
    await this.store.deleteImport(imp.id);
    return { deleted: true };
  }

  private async requireOwnedImport(userId: string, importId: string): Promise<MemoryImport> {
    if (!UUID_RE.test(importId)) throw new NotFoundException('Import not found');
    const imp = await this.store.getImport(importId);
    if (!imp || imp.ownerId !== userId) throw new NotFoundException('Import not found');
    return imp;
  }

  /* ------------------------------- ask -------------------------------- */

  async ask(userId: string, input: { importId?: string; conversationId?: string; question: string }): Promise<AskResult> {
    const question = (input.question ?? '').trim();
    if (!question) throw new BadRequestException('question is required');
    const hasImport = !!input.importId;
    const hasConv = !!input.conversationId;
    if (hasImport === hasConv) {
      throw new BadRequestException('Provide exactly one of importId or conversationId');
    }

    let evidence: Array<{ id: string; senderName: string; content: string; createdAt: Date }>;
    let source: 'import' | 'conversation';
    let aiReadNotice: string | undefined;

    if (hasImport) {
      source = 'import';
      const imp = await this.requireOwnedImport(userId, input.importId as string);
      evidence = await this.retrieveFromImport(imp.id, question, isSummaryQuestion(question));
    } else {
      source = 'conversation';
      if (!this.convs) throw new Error('Ask over a live conversation requires ConversationsService (not wired).');
      if (!this.messages) throw new Error('Ask over a live conversation requires MessagesService (not wired).');
      // Membership first (404 unknown, 403 non-member), then opt-in.
      await this.convs.get(input.conversationId as string, userId);
      const enabled = await this.store.getOptIn(input.conversationId as string);
      if (!enabled) {
        throw new ForbiddenException(
          'AI reading is not enabled for this conversation. Enable it first (POST /conversations/:id/memory-opt-in with enabled=true). AI reading is off by default and never applies to end-to-end encrypted chats.',
        );
      }
      aiReadNotice =
        'This conversation is being read by AI to answer your question (memory opt-in is ON). Messages here are not end-to-end encrypted.';
      evidence = await this.retrieveFromConversation(input.conversationId as string, question, isSummaryQuestion(question));
    }

    if (evidence.length === 0) {
      return {
        answer:
          'I could not find any message in this conversation that relates to your question, so I cannot answer it from the conversation. Try different words, or ask about something that was actually discussed here.',
        citations: [],
        aiReadNotice,
        source,
      };
    }

    await this.checkDailyCap(userId);
    const answer = await this.answerFromEvidence(userId, question, evidence);
    await this.store.recordAiCall(userId, 'ask');
    return { answer, citations: citationsFor(answer, evidence), aiReadNotice, source };
  }

  private async retrieveFromImport(importId: string, question: string, topUp: boolean): Promise<Array<{ id: string; senderName: string; content: string; createdAt: Date }>> {
    const found = await this.store.searchImportMessages(importId, question, MEMORY_RETRIEVAL_TOP_K);
    // Top-up with the latest messages ONLY for summary-style questions
    // ("summarise this chat"): for a specific question with no FTS hit,
    // the honest answer is "no evidence" — topping up would hand the
    // model irrelevant messages and invite a hallucinated answer.
    if (!topUp || found.length >= MEMORY_RETRIEVAL_TOP_K) return found;
    const latest = await this.store.listImportMessages(importId, MEMORY_RETRIEVAL_TOP_K);
    const seen = new Set(found.map((m) => m.id));
    const merged = [...found];
    for (let i = latest.length - 1; i >= 0 && merged.length < MEMORY_RETRIEVAL_TOP_K; i--) {
      if (!seen.has(latest[i].id)) merged.push(latest[i]);
    }
    return merged;
  }

  private async retrieveFromConversation(conversationId: string, question: string, topUp: boolean): Promise<Array<{ id: string; senderName: string; content: string; createdAt: Date }>> {
    // Tokenised search in the memory layer (same per-token shape as
    // import search): MessagesService.search takes a keyword, not a
    // natural question — it matched the whole question as one unit
    // and returned nothing for "متى الاجتماع؟" even when the answer
    // was in the conversation. Its behaviour is unchanged (general
    // message search still takes a keyword); ask() now goes through
    // the store instead.
    const found = await this.store.searchConversationMessages(conversationId, question, MEMORY_RETRIEVAL_TOP_K);
    const byId = new Map<string, { id: string; senderId: string; content: string; createdAt: Date }>();
    for (const m of found) byId.set(m.id, { id: m.id, senderId: m.senderId, content: m.content ?? '', createdAt: m.createdAt });
    if (topUp && found.length < MEMORY_RETRIEVAL_TOP_K) {
      const latest = await this.messages!.list(conversationId, MEMORY_RETRIEVAL_TOP_K);
      for (const m of latest) if (!byId.has(m.id)) byId.set(m.id, { id: m.id, senderId: m.senderId, content: m.content ?? '', createdAt: m.createdAt });
    }
    const out: Array<{ id: string; senderName: string; content: string; createdAt: Date }> = [];
    for (const m of byId.values()) {
      const sender = await this.users?.findById(m.senderId).catch(() => undefined);
      out.push({ id: m.id, senderName: sender?.displayName ?? m.senderId, content: m.content ?? '', createdAt: m.createdAt });
    }
    // Keep search-ranked messages first, then the recency top-up.
    const rankedIds = new Set(found.map((m) => m.id));
    out.sort((a, b) => Number(rankedIds.has(b.id)) - Number(rankedIds.has(a.id)) || b.createdAt.getTime() - a.createdAt.getTime());
    return out.slice(0, MEMORY_RETRIEVAL_TOP_K);
  }

  private async checkDailyCap(userId: string): Promise<void> {
    const limit = memoryDailyAiLimit();
    const used = await this.store.countAiCallsToday(userId);
    if (used >= limit) {
      // NOTE: this @nestjs/common install does not export
      // TooManyRequestsException — the codebase pattern (transcription
      // controller) is HttpException + HttpStatus.TOO_MANY_REQUESTS.
      throw new HttpException(
        `Daily memory AI limit reached (${used}/${limit} questions + extractions today). It resets at midnight UTC.`,
        HttpStatus.TOO_MANY_REQUESTS,
      );
    }
  }

  private async answerFromEvidence(userId: string, question: string, evidence: Array<{ id: string; senderName: string; content: string; createdAt: Date }>): Promise<string> {
    if (!this.gateway) throw new Error('AI gateway is not configured (no AiGatewayService wired).');
    const numbered = evidence
      .map((m, i) => `[${i + 1}] ${m.senderName} (${m.createdAt.toISOString().slice(0, 10)}): ${m.content}`)
      .join('\n');
    const res = await this.gateway.chatFreeTier(
      {
        model: 'qwen/qwen3.8-27b',
        messages: [
          {
            role: 'system',
            content:
              'You answer questions ONLY from the numbered conversation messages below. ' +
              'Every factual claim in your answer must cite the message number(s) it comes from, like [1] or [2, 3]. ' +
              'Do not use outside knowledge and do not invent anything. ' +
              'If the messages do not contain enough evidence to answer, say so plainly instead of guessing. ' +
              'Answer in the same language as the question.',
          },
          { role: 'user', content: `Messages:\n${numbered}\n\nQuestion: ${question}` },
        ],
      },
      { userId },
    );
    return (res.content ?? '').trim() || 'I could not produce an answer from these messages.';
  }

  /* ----------------------------- opt-in ------------------------------ */

  async setOptIn(userId: string, conversationId: string, enabled: boolean): Promise<{ enabled: boolean }> {
    if (typeof enabled !== 'boolean') throw new BadRequestException('enabled must be a boolean');
    if (!this.convs) throw new Error('Memory opt-in requires ConversationsService (not wired).');
    await this.convs.get(conversationId, userId); // 404 unknown, 403 non-member
    return { enabled: await this.store.setOptIn(conversationId, enabled) };
  }

  async getOptIn(userId: string, conversationId: string): Promise<{ enabled: boolean }> {
    if (!this.convs) throw new Error('Memory opt-in requires ConversationsService (not wired).');
    await this.convs.get(conversationId, userId);
    return { enabled: await this.store.getOptIn(conversationId) };
  }

  /* ---------------------------- decisions ----------------------------- */

  async listDecisions(userId: string, conversationId: string): Promise<Decision[]> {
    await this.requireMember(userId, conversationId);
    return this.store.listDecisions(conversationId);
  }

  async createDecision(userId: string, conversationId: string, input: { text: string; kind: DecisionKind; dueAt?: string }): Promise<Decision> {
    await this.requireMember(userId, conversationId);
    const text = (input.text ?? '').trim();
    if (!text) throw new BadRequestException('text is required');
    if (input.kind !== 'decision' && input.kind !== 'appointment') {
      throw new BadRequestException("kind must be 'decision' or 'appointment'");
    }
    return this.store.createDecision({
      conversationId,
      text,
      kind: input.kind,
      dueAt: parseDueAt(input.dueAt),
      createdBy: userId,
    });
  }

  async updateDecision(userId: string, id: string, patch: { text?: string; kind?: DecisionKind; dueAt?: string }): Promise<Decision> {
    const existing = await this.requireDecisionForMember(userId, id);
    if (patch.text !== undefined && !patch.text.trim()) throw new BadRequestException('text must not be empty');
    if (patch.kind !== undefined && patch.kind !== 'decision' && patch.kind !== 'appointment') {
      throw new BadRequestException("kind must be 'decision' or 'appointment'");
    }
    const updated = await this.store.updateDecision(existing.id, {
      text: patch.text?.trim(),
      kind: patch.kind,
      dueAt: patch.dueAt !== undefined ? parseDueAt(patch.dueAt) : undefined,
    });
    if (!updated) throw new NotFoundException('Decision not found');
    return updated;
  }

  async deleteDecision(userId: string, id: string): Promise<{ deleted: boolean }> {
    const existing = await this.requireDecisionForMember(userId, id);
    await this.store.deleteDecision(existing.id);
    return { deleted: true };
  }

  /**
   * On-demand extraction: the gateway reads the last messages and
   * returns decisions/appointments as JSON. Members only, opt-in
   * required (it is AI reading the conversation), shares the daily cap.
   */
  async extractDecisions(userId: string, conversationId: string): Promise<Decision[]> {
    await this.requireMember(userId, conversationId);
    if (!this.messages) throw new Error('Decision extraction requires MessagesService (not wired).');
    if (!this.gateway) throw new Error('AI gateway is not configured (no AiGatewayService wired).');
    const enabled = await this.store.getOptIn(conversationId);
    if (!enabled) {
      throw new ForbiddenException(
        'AI reading is not enabled for this conversation. Enable it first (POST /conversations/:id/memory-opt-in with enabled=true).',
      );
    }
    const recent = await this.messages.list(conversationId, MEMORY_EXTRACT_WINDOW);
    if (recent.length === 0) return [];
    await this.checkDailyCap(userId);
    const numbered = recent
      .map((m, i) => `[${i + 1}] ${m.createdAt.toISOString().slice(0, 10)}: ${(m.content ?? '').replace(/\s+/g, ' ').trim()}`)
      .join('\n');
    const res = await this.gateway.chatFreeTier(
      {
        model: 'qwen/qwen3.8-27b',
        messages: [
          {
            role: 'system',
            content:
              'Extract decisions and appointments from the numbered chat messages below. ' +
              'Reply with ONLY a JSON array, no other text: [{"text": "...", "kind": "decision" | "appointment", "dueAt": "ISO date or null", "messageRef": <number or null>}]. ' +
              'Include only clear decisions ("we agreed to ...") and appointments ("meeting on ...", "call tomorrow at ..."). ' +
              'Do not invent anything; if there is nothing, reply [].',
          },
          { role: 'user', content: `Messages:\n${numbered}` },
        ],
      },
      { userId },
    );
    await this.store.recordAiCall(userId, 'extract');
    const items = parseExtractedJson(res.content ?? '');
    const existing = await this.store.listDecisions(conversationId);
    const known = new Set(existing.map((d) => d.text.trim().toLowerCase()));
    const created: Decision[] = [];
    for (const item of items) {
      if (known.has(item.text.trim().toLowerCase())) continue;
      const messageId =
        item.messageRef !== null && item.messageRef !== undefined && recent[item.messageRef - 1]
          ? recent[item.messageRef - 1].id
          : null;
      const d = await this.store.createDecision({
        conversationId,
        text: item.text.trim(),
        kind: item.kind,
        dueAt: item.dueAt ? parseDueAt(item.dueAt) : null,
        messageId,
        createdBy: userId,
      });
      known.add(d.text.trim().toLowerCase());
      created.push(d);
    }
    return created;
  }

  private async requireMember(userId: string, conversationId: string): Promise<void> {
    if (!this.convs) throw new Error('Conversation membership check requires ConversationsService (not wired).');
    await this.convs.get(conversationId, userId); // 404 unknown, 403 non-member
  }

  private async requireDecisionForMember(userId: string, id: string): Promise<Decision> {
    if (!UUID_RE.test(id)) throw new NotFoundException('Decision not found');
    const d = await this.store.getDecision(id);
    if (!d) throw new NotFoundException('Decision not found');
    await this.requireMember(userId, d.conversationId);
    return d;
  }

  /* ---------------------------- guest links --------------------------- */

  async createGuestLink(userId: string, conversationId: string, expiresInDays?: number): Promise<{ id: string; token: string; url: string; expiresAt: Date }> {
    await this.requireMember(userId, conversationId);
    const days = expiresInDays === undefined ? GUEST_LINK_DEFAULT_DAYS : Math.floor(expiresInDays);
    if (!Number.isFinite(days) || days < 1 || days > GUEST_LINK_MAX_DAYS) {
      throw new BadRequestException(`expiresInDays must be between 1 and ${GUEST_LINK_MAX_DAYS}`);
    }
    const token = randomBytes(32).toString('base64url');
    const expiresAt = new Date(Date.now() + days * 24 * 60 * 60 * 1000);
    const link = await this.store.createGuestLink({
      conversationId,
      tokenHash: hashGuestToken(token),
      expiresAt,
      createdBy: userId,
    });
    return { id: link.id, token, url: guestUrl(token), expiresAt };
  }

  async revokeGuestLink(userId: string, id: string): Promise<{ revoked: boolean }> {
    if (!UUID_RE.test(id)) throw new NotFoundException('Guest link not found');
    const link = await this.store.getGuestLink(id);
    if (!link) throw new NotFoundException('Guest link not found');
    await this.requireMember(userId, link.conversationId);
    await this.store.revokeGuestLink(id);
    return { revoked: true };
  }

  /**
   * Resolve a guest token to its read-only page data. Every failure is
   * a plain 404 (never leaks whether the token existed, expired, or was
   * revoked). The token grants NOTHING else: no API access, no member
   * list beyond display names, no emails, no writing.
   */
  async getGuestPage(token: string, rateLimitKey: string): Promise<GuestPageData> {
    this.checkGuestRateLimit(rateLimitKey);
    if (!token || typeof token !== 'string') throw new NotFoundException('Guest link not found');
    const link = await this.store.findGuestLinkByHash(hashGuestToken(token));
    if (!link || link.revokedAt || link.expiresAt.getTime() <= Date.now()) {
      throw new NotFoundException('Guest link not found');
    }
    if (!this.convs || !this.messages) throw new Error('Guest page requires ConversationsService + MessagesService (not wired).');
    const conv = await this.convs.get(link.conversationId);
    const rows = await this.messages.list(link.conversationId, 100);
    const messages: GuestPageData['messages'] = [];
    for (const m of rows) {
      const sender = await this.users?.findById(m.senderId).catch(() => undefined);
      messages.push({ senderName: sender?.displayName ?? 'Member', content: m.content ?? '', createdAt: m.createdAt });
    }
    const decisions = await this.store.listDecisions(link.conversationId);
    return { title: conv.title ?? 'BlablaX conversation', messages, decisions };
  }

  private checkGuestRateLimit(key: string): void {
    const now = Date.now();
    const windowStart = now - 60_000;
    const hits = (this.guestHits.get(key) ?? []).filter((t) => t > windowStart);
    if (hits.length >= GUEST_RATE_LIMIT_PER_MINUTE) {
      throw new HttpException('Too many guest-page requests. Try again in a minute.', HttpStatus.TOO_MANY_REQUESTS);
    }
    hits.push(now);
    this.guestHits.set(key, hits);
  }
}

/** Base URL for guest links (Render public URL by default). */
export function guestUrl(token: string): string {
  const base = (process.env.PUBLIC_BASE_URL ?? 'https://blablax-we.onrender.com').replace(/\/+$/, '');
  // NOTE (contract deviation): the app's global prefix is /api/v1, so
  // the guest page is served at /api/v1/guest/:token — the URL carries
  // the prefix so the link actually opens. See memory.controller.ts.
  return `${base}/api/v1/guest/${token}`;
}

function parseDueAt(raw?: string | null): Date | null {
  if (!raw) return null;
  const d = new Date(raw);
  return Number.isNaN(d.getTime()) ? null : d;
}

/** Build the ask citations from the answer's [n] references. */
export function citationsFor(
  answer: string,
  evidence: Array<{ id: string; senderName: string; content: string; createdAt: Date }>,
): AskCitation[] {
  const refs = new Set<number>();
  for (const m of answer.matchAll(/\[(\d+)\]/g)) {
    const n = Number(m[1]);
    if (n >= 1 && n <= evidence.length) refs.add(n);
  }
  // If the model cited nothing, ground the answer in the top evidence
  // instead of returning an uncited answer.
  const picked = refs.size > 0 ? [...refs].sort((a, b) => a - b) : evidence.slice(0, 3).map((_, i) => i + 1);
  return picked.map((n) => {
    const m = evidence[n - 1];
    return { messageId: m.id, snippet: snippetOf(m.content), senderName: m.senderName, createdAt: m.createdAt };
  });
}

interface ExtractedItem {
  text: string;
  kind: DecisionKind;
  dueAt?: string | null;
  messageRef?: number | null;
}

export function parseExtractedJson(content: string): ExtractedItem[] {
  const start = content.indexOf('[');
  const end = content.lastIndexOf(']');
  if (start === -1 || end === -1 || end <= start) return [];
  try {
    const parsed: unknown = JSON.parse(content.slice(start, end + 1));
    if (!Array.isArray(parsed)) return [];
    const out: ExtractedItem[] = [];
    for (const item of parsed) {
      if (!item || typeof item !== 'object') continue;
      const rec = item as Record<string, unknown>;
      if (typeof rec.text !== 'string' || !rec.text.trim()) continue;
      if (rec.kind !== 'decision' && rec.kind !== 'appointment') continue;
      out.push({
        text: rec.text,
        kind: rec.kind,
        dueAt: typeof rec.dueAt === 'string' ? rec.dueAt : null,
        messageRef: typeof rec.messageRef === 'number' ? rec.messageRef : null,
      });
    }
    return out;
  } catch {
    return [];
  }
}
