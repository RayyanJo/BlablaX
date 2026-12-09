import { BadRequestException, ForbiddenException, forwardRef, Inject, Injectable, Logger, NotFoundException, OnModuleDestroy, OnModuleInit, Optional } from '@nestjs/common';
import { MessageType } from './dto';
import { normalizeArabicText } from './arabic-normalize';
import { MESSAGE_REPOSITORY, MessageRepository, OFFLINE_QUEUE_STORE, STARRED_REPOSITORY, StarredMessageRepository, USER_REPOSITORY, UserRepository } from '../database/repositories';
import type { OfflineQueueStore } from '../database/offline-queue-store';
import { InMemoryMessageDeliveryStore, MessageDelivery, MessageDeliveryStore } from './delivery.store';
import { ConversationsService } from '../conversations/conversations.service';
import { ConversationType } from '../conversations/dto';
import { MetricsService } from '../common/observability/metrics.service';
import { NotificationsService } from '../notifications/notifications.service';
import { MediaService } from '../media/media.service';
import { REALTIME_EMITTER } from '../realtime/realtime-emitter';
import type { RealtimeEmitter } from '../realtime/realtime-emitter';
import { MentionService, MentionRefusalError } from '../ai/mention.service';
import { MENTION_CONTEXT_MESSAGES, parseAiMention } from '../ai/mention';
import { memorySearchTokens } from '../memory/memory.store';
export interface Message { id: string; conversationId: string; senderId: string; type: MessageType; content?: string; mediaId?: string; /** Fresh presigned GET URL for the message's media (list/send/search enrichment). Null when the asset is not ready (or S3 is unconfigured); absent when the message has no media. */ mediaUrl?: string | null; replyToId?: string; createdAt: Date; editedAt?: Date; deletedAt?: Date; readBy: string[]; reactions?: MessageReactionView[]; replyTo?: QuotedMessage | null; /** From messages.is_e2ee_encrypted (always false today — E2EE is design-only); when real E2EE lands, the push trigger uses it for the generic body. */ isE2eeEncrypted?: boolean; /** True when the sender is the BlablaX AI assistant (ai@blablax.local): the client shows the AI badge on these messages. Resolved in enrichment by comparing senderId to the AI user id; false/absent otherwise. */ isAiReply?: boolean; /** Citations grounding an AI reply: the source messages the question matched (token-based retrieval, same as the memory-ask API). Contract with the app: optional JSON field "citations": [{messageId, content}]. Persisted on the message row (migration 012 `citations` JSONB), so a re-listed AI reply carries them — never baked into the reply text. */ citations?: Array<{ messageId: string; content: string }>; /** Model id that actually served an AI reply (failover-aware: the model that really answered, not the one requested). Set on the delivered @AI reply object (and returned by ask-ai); absent on non-AI messages. */ model?: string; /** Whether the viewer starred this message (false when no starred store is wired). Attached by send/list/search/edit/markRead. */ starredByMe?: boolean; }
/** One row of GET /starred: the message plus who sent it, where it lives, and when it was starred. */
export interface StarredMessageItem { id: string; conversationId: string; conversationTitle?: string; senderId: string; senderDisplayName?: string; type: MessageType; content?: string; createdAt: Date; starredAt: Date; }
/** One emoji group on a message: the emoji, how many users reacted, and who. */
export interface MessageReaction { emoji: string; count: number; userIds: string[]; }
/** A reaction group as returned to a caller, with their own state flagged. */
export interface MessageReactionView extends MessageReaction { reactedByMe: boolean; }
/** The quoted original of a reply. Null when there is no quote, or when the original was deleted / is missing / belongs to another conversation (silent-delete rule: deleted content is never surfaced, not even as a quote). */
export interface QuotedMessage { id: string; senderId: string; content: string; }
export interface QueuedMessage { message: Message; queuedAt: Date; reason: 'recipient_offline'; }
/** Canonical UUID shape (v1–v5). Pg throws a 500 on a non-UUID id sent to a uuid column, so ids from the client are validated against this first and 404 instead (same rule as conversations / users). */
const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
/** One citation snippet: the source message flattened to one line, capped like the memory-ask API's snippet (200 chars). */
export function citationSnippet(content: string): string {
  const flat = (content ?? '').replace(/\s+/g, ' ').trim();
  return flat.length > 200 ? `${flat.slice(0, 200)}…` : flat;
}
/** Media message types: an image / video / voice / file message is meaningless without the asset it points at. */
const MEDIA_TYPES: ReadonlySet<MessageType> = new Set([MessageType.IMAGE, MessageType.VIDEO, MessageType.VOICE, MessageType.FILE]);
/** How often the disappearing-message sweeper runs (5 minutes). */
export const EXPIRY_SWEEP_INTERVAL_MS = 5 * 60 * 1000;
/** Max messages soft-deleted per conversation per sweep (small batches). */
export const EXPIRY_SWEEP_BATCH = 100;
/**
 * Ask-AI fallback window (fix round 3): when a question matches no
 * message, "ask your conversation" grounds the answer in the most
 * recent messages instead of answering with no context. Also the
 * history size askAi hands to the model in that case (vs the usual
 * MENTION_CONTEXT_MESSAGES = 20).
 */
export const ASK_AI_FALLBACK_MESSAGES = 50;
/**
 * MessagesService — business rules only. Message rows live in the injected
 * MessageRepository (Postgres `messages` when DATABASE_URL is set, otherwise
 * the clearly-labelled in-memory fallback). The offline queue lives in the
 * injected OfflineQueueStore (Redis when REDIS_URL is set — survives a
 * restart — otherwise in-memory only, lost on restart).
 *
 * Search is scoped to conversations the caller participates in: the
 * service resolves the caller's conversation ids and passes them to the
 * repository, which never searches outside that set. The query is
 * normalised first (see `messages/arabic-normalize.ts`: hamza/alef
 * unification, diacritics stripped) and results are ranked — exact
 * normalised matches first, then trigram-similar matches (Pg:
 * `ts_rank` + `similarity()` over `content_normalized`, migration 002;
 * in-memory: the same trigram Dice coefficient).
 *
 * Reactions + quote-reply: every message returned by send/list/search/
 * edit/markRead carries `reactions` ([{emoji, count, userIds,
 * reactedByMe}]) and `replyTo` (null, or {id, senderId, content} of the
 * original). A reply quoting a deleted/missing/cross-conversation
 * message resolves to replyTo null — never a tombstone.
 *
 * Stars: the same messages also carry `starredByMe` (one batched
 * lookup per request). toggleStar / listStarred are per-user; deleting
 * a message removes all of its stars, so a deleted message can never
 * resurface through the starred list.
 *
 * Silent delete: delete soft-deletes (deleted_at set, content NULL) and
 * returns {deleted: true, messageId} — never the row, never a
 * placeholder. List/search already filter deleted rows; the offline
 * queue is re-checked on drain, so a message deleted after it was
 * queued is never delivered later.
 *
 * Disappearing messages: a conversation's `disappearingSeconds` timer
 * (null = off) makes messages vanish once created_at + timer passes.
 * Expiry is enforced twice: a periodic sweep (every 5 minutes, small
 * batches, `deleteExpiredMessages`) soft-deletes expired rows, and
 * list/search filter expired messages at read time, so a message past
 * expiry is never listed even if the sweep has not run yet.
 *
 * Read receipts: the durable read signal is the message's `readBy`
 * array. The per-participant sent/delivered/read breakdown lives in
 * the delivery store — in-memory only until `message_deliveries` lands
 * in a migration (see delivery.store.ts / MIGRATION_NOTE_002.md).
 *
 * Live events: send/edit/delete/reaction fan out through the injected
 * RealtimeEmitter (`message:new` / `message:edited` /
 * `message:deleted` / `message:reaction`) when one is wired (the
 * RealtimeModule provides it; the emitter is @Optional so unit tests
 * and non-realtime contexts keep working without it).
 */
@Injectable()
export class MessagesService implements OnModuleInit, OnModuleDestroy {
  private readonly logger = new Logger(MessagesService.name);
  private expiryTimer?: NodeJS.Timeout;
  /** Delivery store is a field, not a constructor parameter (same pattern
   * as AgentService's store): it has no Postgres implementation yet, so
   * there is no DI token to inject. Swap for a Pg store when the
   * `message_deliveries` migration lands. */
  private readonly deliveries: MessageDeliveryStore = new InMemoryMessageDeliveryStore();

  constructor(
    @Inject(MESSAGE_REPOSITORY) private readonly repo: MessageRepository,
    @Inject(OFFLINE_QUEUE_STORE) private readonly queue: OfflineQueueStore,
    @Optional() private readonly convs?: ConversationsService,
    @Optional() private readonly metrics?: MetricsService,
    // forwardRef: the gateway (which provides this token) injects
    // MessagesService back, so both sides of the cycle are deferred.
    @Optional() @Inject(forwardRef(() => REALTIME_EMITTER)) private readonly realtime?: RealtimeEmitter,
    // Production push trigger (optional so unit tests and non-push
    // contexts keep working without it): notifyNewMessage is
    // best-effort and never fails message delivery.
    @Optional() private readonly notifications?: NotificationsService,
    @Optional() @Inject(USER_REPOSITORY) private readonly users?: UserRepository,
    // Starred messages (optional so older unit tests that construct this
    // service without a starred store keep working; toggleStar /
    // listStarred throw a plain error when it is not wired, and
    // enrichment defaults starredByMe to false).
    @Optional() @Inject(STARRED_REPOSITORY) private readonly starred?: StarredMessageRepository,
    // Media (optional so older unit tests keep working): validates
    // mediaId on send and resolves mediaUrl on enrichment. The real
    // module always wires it via MediaModule.
    @Optional() private readonly media?: MediaService,
    // @AI mention handler (AI round, part 1 — optional so older unit
    // tests and non-AI contexts keep working without it; forwardRef
    // because AiModule does not depend on MessagesModule, but the
    // MentionService token lives there). When unwired, @AI mentions
    // are inert: messages send exactly as before.
    @Optional() @Inject(forwardRef(() => MentionService)) private readonly mention?: MentionService,
  ) {}
  /** Cached AI user id for isAiReply enrichment (undefined = not yet
   * resolved, null = no mention service / no AI user row). Set by the
   * mention path itself whenever it delivers an AI message, so the
   * cache can never go stale after the AI user is first created. */
  private aiUserIdCache: string | null | undefined;
  onModuleInit() {
    // Disappearing-message sweeper: no separate service/process — a
    // lightweight interval inside this backend. unref() so it never
    // keeps the process (or jest) alive on its own.
    this.expiryTimer = setInterval(() => {
      this.deleteExpiredMessages().catch((err) => this.logger.warn(`disappearing-message sweep failed: ${(err as Error).message}`));
    }, EXPIRY_SWEEP_INTERVAL_MS);
    this.expiryTimer.unref?.();
  }
  onModuleDestroy() { if (this.expiryTimer) clearInterval(this.expiryTimer); }
  async send(conversationId: string, senderId: string, type: MessageType, content?: string, mediaId?: string, replyToId?: string, participantIds?: string[]): Promise<Message> {
    // Reliability round, item 7 — input validation, before anything
    // else (fail fast on a malformed payload):
    // - a TEXT message needs non-empty content (empty / whitespace-only
    //   / missing content is a 400, not a blank bubble in the chat);
    // - an image / video / voice / file message needs a mediaId (a
    //   media message with no asset is a 400, not a broken bubble).
    // SYSTEM / DOLPHIN messages are system-generated and intentionally
    // unvalidated here (DOLPHIN is sent with empty content today).
    if (type === MessageType.TEXT && !content?.trim()) {
      throw new BadRequestException('Text messages require non-empty content');
    }
    if (MEDIA_TYPES.has(type) && !mediaId) {
      throw new BadRequestException('Media messages require mediaId');
    }
    // Security round C — block enforcement (fail-closed, before the
    // message is persisted): when the user repository is wired and
    // participantIds names other participants, a block in EITHER
    // direction between the sender and ANY other participant refuses
    // the whole send with 403 (isBlocked is symmetric, so one call
    // per other participant covers both directions). This covers DMs
    // (the single other participant) and groups (any participant).
    // Documented trade-off: one member can therefore silence another
    // in every shared group; the softer per-recipient delivery
    // filtering is a later round, not this one. When no user
    // repository is wired (older manual constructions) or
    // participantIds is empty/undefined, the check is skipped and
    // send behaves exactly as before.
    if (this.users && participantIds && participantIds.length > 0) {
      const others = participantIds.filter((id) => id !== senderId);
      for (const other of others) {
        if (await this.users.isBlocked(senderId, other)) {
          throw new ForbiddenException('Cannot send a message to a blocked user');
        }
      }
    }
    // Media gate (Phase 1 batch B): an image/video/voice/file message
    // carrying a mediaId must reference a ready asset the sender owns
    // (400 otherwise). Messages without a mediaId are unchanged.
    if (mediaId && (type === MessageType.IMAGE || type === MessageType.VIDEO || type === MessageType.VOICE || type === MessageType.FILE)) {
      await this.media?.requireReadyOwnedAsset(mediaId, senderId);
    }
    // Fix round 3 — the reply target must exist in THIS conversation:
    // reply_to_id is a Postgres FK (migrations/001_init.sql), so a
    // missing original made the INSERT violate it and the send blew up
    // with a 500. A missing / cross-conversation original is a 404
    // instead. Only well-formed UUIDs are checked: a malformed
    // replyToId keeps the reliability-round (8c) behaviour — the
    // message is created and its quote resolves to null (pinned by
    // messages-validation.spec.ts). A soft-deleted original is
    // deliberately NOT a 404 either: the reply is still created and
    // its quote resolves to null at enrichment (silent-delete rule —
    // deleted content is never surfaced).
    if (replyToId && UUID_RE.test(replyToId)) {
      const orig = await this.repo.findById(replyToId);
      if (!orig || orig.conversationId !== conversationId) throw new NotFoundException('Replied message not found');
    }
    const created = await this.repo.create({ conversationId, senderId, type, content, mediaId, replyToId });
    // Delivery rows for every other participant start as 'sent'.
    const recipients = (participantIds ?? []).filter((id) => id !== senderId);
    if (recipients.length > 0) await this.deliveries.recordSent(created.id, recipients);
    // Auto-unarchive for the RECIPIENTS (not the sender): a new message
    // brings the conversation back into their list. Best-effort — it
    // must never fail message delivery.
    if (recipients.length > 0) {
      await this.convs?.clearArchivedForConversationExcept(conversationId, senderId).catch((err) =>
        this.logger.warn(`auto-unarchive failed: ${(err as Error).message}`),
      );
    }
    this.metrics?.recordMessageSent();
    const message = await this.enrich(created, senderId);
    this.realtime?.emitMessage(conversationId, message);
    // Production push trigger — fire-and-forget: notifyNewMessage is
    // best-effort and never throws, so a push failure can never fail
    // or delay message delivery. The catch below is belt and braces.
    void this.notifyPush(conversationId, message, senderId, recipients).catch((err) =>
      this.logger.warn(`push trigger failed: ${(err as Error).message}`),
    );
    // @AI mention (AI round, part 1): fire-and-forget AFTER the
    // user's message is saved and emitted — the reply (or its honest
    // system note) arrives later via the realtime emitter. It never
    // delays or fails this send; its own catch is belt and braces.
    if (type === MessageType.TEXT && content?.trim()) {
      void this.handleAiMention(conversationId, senderId, content, message, recipients).catch((err) =>
        this.logger.warn(`@AI mention handling failed: ${(err as Error).message}`),
      );
    }
    return message;
  }
  /**
   * @AI mention handling (AI round, part 1).
   *
   * Loop prevention is two-fold: (1) AI replies are written through
   * deliverAssistantMessage (repo.create directly), never through
   * send(), so they can never re-enter this hook; (2) a message whose
   * sender IS the AI user is ignored here even if it contains a
   * mention (belt and braces, e.g. if a future path routes AI
   * messages through send()).
   *
   * Quota / unknown-model / E2EE / provider failures surface as a
   * short SYSTEM note (MentionRefusalError) instead of a reply, so
   * the user always learns why there is no answer. Nothing here can
   * throw out to the caller — handleAiMention's caller also catches.
   */
  private async handleAiMention(
    conversationId: string,
    senderId: string,
    content: string,
    triggerMessage: Message,
    participantIds: string[],
  ): Promise<void> {
    if (!this.mention) return;
    const parsed = parseAiMention(content);
    if (!parsed) return;
    const aiUserId = await this.mention.getAiUserId().catch(() => undefined);
    if (!aiUserId || senderId === aiUserId) return;
    this.aiUserIdCache = aiUserId;
    let reply: string;
    let replyModel: string | undefined;
    try {
      const history = await this.repo.list(conversationId, MENTION_CONTEXT_MESSAGES);
      const result = await this.mention.generateReply({
        userId: senderId,
        conversationId,
        history,
        prompt: parsed.prompt,
        requestedModel: parsed.requestedModel,
        isE2ee: triggerMessage.isE2eeEncrypted ?? false,
        aiUserId,
      });
      reply = result.content;
      replyModel = result.model;
    } catch (err) {
      const note =
        err instanceof MentionRefusalError
          ? err.note
          : 'The AI assistant could not reply right now. Please try again later.';
      if (!(err instanceof MentionRefusalError)) {
        this.logger.warn(`@AI reply failed: ${(err as Error).message}`);
      }
      await this.deliverAssistantMessage(conversationId, aiUserId, MessageType.SYSTEM, note, participantIds).catch(
        (deliveryErr) => this.logger.warn(`@AI system note failed: ${(deliveryErr as Error).message}`),
      );
      return;
    }
    // The reply quotes the triggering message (replyToId), like a
    // human answering in-thread. Citations from the retrieval step
    // ride on the delivered message object (never in the reply text).
    // The trigger itself is excluded: a question must never cite
    // itself as its own evidence.
    const { citations } = await this.retrieveCitations(conversationId, parsed.prompt, 3, triggerMessage.id);
    await this.deliverAssistantMessage(
      conversationId,
      aiUserId,
      MessageType.TEXT,
      reply,
      participantIds,
      triggerMessage.id,
      citations,
      replyModel,
    ).catch((err) => this.logger.warn(`@AI reply delivery failed: ${(err as Error).message}`));
  }
  /**
   * Token-based retrieval over one conversation — the same retrieval
   * the memory-ask API uses (memorySearchTokens: normalised tokens,
   * stop-words dropped; per-token search over the messages table,
   * ranked by matched-token count, then recency). It reuses the
   * message repository's search (whole-query on Postgres, trigram on
   * the in-memory fallback) one token at a time, because a whole
   * natural question never matches a message verbatim.
   *
   * Fallback (fix round 3): when NOTHING matches — including a
   * question with no searchable tokens at all — the answer is
   * grounded in the most recent ASK_AI_FALLBACK_MESSAGES messages
   * instead (newest first, the trigger / empty-content messages
   * excluded), so "ask your conversation" never answers with no
   * context. usedFallback tells the caller the history window grew.
   *
   * Never throws: a failed retrieval means no citations, never a
   * failed reply. Deleted messages never ground an answer (the
   * repository search / list already excludes them).
   */
  private async retrieveCitations(
    conversationId: string,
    question: string,
    topK = 3,
    excludeId?: string,
  ): Promise<{ citations: Array<{ messageId: string; content: string }>; usedFallback: boolean }> {
    try {
      const tokens = memorySearchTokens(question);
      const matched = new Map<string, { content: string; createdAt: Date; count: number }>();
      for (const token of tokens) {
        const hits = await this.repo.search(token, [conversationId], topK);
        for (const hit of hits) {
          if (hit.id === excludeId) continue;
          if (!hit.content?.trim()) continue;
          const prev = matched.get(hit.id);
          if (prev) prev.count += 1;
          else matched.set(hit.id, { content: hit.content, createdAt: hit.createdAt, count: 1 });
        }
      }
      if (matched.size > 0) {
        return {
          citations: [...matched.entries()]
            .sort((a, b) => b[1].count - a[1].count || b[1].createdAt.getTime() - a[1].createdAt.getTime())
            .slice(0, topK)
            .map(([messageId, hit]) => ({ messageId, content: citationSnippet(hit.content) })),
          usedFallback: false,
        };
      }
      // No match at all: fall back to the most recent messages.
      // repo.list is chronological (oldest → newest) and already
      // excludes deleted rows; take the last topK after excluding the
      // trigger / empty content, newest first.
      const recent = await this.repo.list(conversationId, ASK_AI_FALLBACK_MESSAGES);
      const citations = recent
        .filter((m) => m.id !== excludeId && m.content?.trim())
        .slice(-topK)
        .reverse()
        .map((m) => ({ messageId: m.id, content: citationSnippet(m.content!) }));
      return { citations, usedFallback: true };
    } catch (err) {
      this.logger.warn(`@AI citation retrieval failed: ${(err as Error).message}`);
      return { citations: [], usedFallback: false };
    }
  }
  /**
   * Private @AI Q&A for a group (or DM): POST /conversations/:id/ask-ai.
   *
   * Persists NOTHING — no user message, no AI message, no realtime
   * emit, no push, no auto-unarchive. Same generation path as the @AI
   * mention reply (same last-20 history — last-50 when the no-match
   * fallback grounds the answer —, same model rules, same E2EE
   * refusal, same free-tier daily quota through
   * MentionService.generateReply), so the answer is identical to
   * asking @AI in the chat — only the asker ever sees it. Citations
   * come from the same retrieval as the mention path.
   */
  async askAi(
    userId: string,
    conversationId: string,
    prompt: string,
    requestedModel?: string,
  ): Promise<{ reply: string; citations: Array<{ messageId: string; content: string }>; model: string }> {
    const question = (prompt ?? '').trim();
    if (!question) throw new BadRequestException('prompt is required');
    if (!this.mention) {
      throw new Error('The AI assistant is not configured on this server yet. Please try again later.');
    }
    if (!this.convs) throw new Error('Private AI questions require ConversationsService (not wired).');
    // Membership first (404 unknown, 403 non-member) — the same
    // check the mention path gets for free inside send().
    await this.convs.get(conversationId, userId);
    // Retrieval FIRST (fix round 3): when nothing matches, the
    // fallback grounds the answer in the last
    // ASK_AI_FALLBACK_MESSAGES messages, so the model gets that same
    // wider history window instead of the usual last-20.
    const { citations, usedFallback } = await this.retrieveCitations(conversationId, question);
    const historyLimit = usedFallback ? ASK_AI_FALLBACK_MESSAGES : MENTION_CONTEXT_MESSAGES;
    const history = await this.repo.list(conversationId, historyLimit);
    const aiUserId = await this.mention.getAiUserId().catch(() => undefined);
    if (!aiUserId) {
      throw new Error('The AI assistant is not configured on this server yet. Please try again later.');
    }
    // E2EE rule, same as the mention path: the AI cannot read an
    // encrypted conversation. E2EE is design-only today (always
    // false), so this is a placeholder that already refuses correctly.
    const isE2ee = history.some((m) => m.isE2eeEncrypted);
    const result = await this.mention.generateReply({
      userId,
      conversationId,
      history,
      prompt: question,
      requestedModel,
      isE2ee,
      aiUserId,
    });
    return { reply: result.content, citations, model: result.model };
  }
  /**
   * Deliver a message from the AI assistant (reply or system note)
   * without going through send(): no input validation, no block
   * check (the assistant is not a participant), no mention hook
   * re-entry. Delivery rows, auto-unarchive, enrichment, realtime
   * emit and push mirror send()'s tail.
   */
  private async deliverAssistantMessage(
    conversationId: string,
    senderId: string,
    type: MessageType,
    content: string,
    participantIds: string[],
    replyToId?: string,
    citations?: Array<{ messageId: string; content: string }>,
    model?: string,
  ): Promise<Message> {
    this.aiUserIdCache = senderId;
    // Citations are persisted on the message row (migration 012), so a
    // re-listed AI reply still carries them (fix round 2, item 4).
    const created = await this.repo.create({ conversationId, senderId, type, content, replyToId, citations: citations?.length ? citations : undefined });
    const recipients = (participantIds ?? []).filter((id) => id !== senderId);
    if (recipients.length > 0) await this.deliveries.recordSent(created.id, recipients);
    if (recipients.length > 0) {
      await this.convs?.clearArchivedForConversationExcept(conversationId, senderId).catch((err) =>
        this.logger.warn(`auto-unarchive failed: ${(err as Error).message}`),
      );
    }
    const message = await this.enrich(created, senderId);
    // The serving model rides on the delivered object (the row has no
    // model column — the realtime emit below serialises this object to
    // the app, so the field survives JSON as-is).
    if (model) message.model = model;
    this.realtime?.emitMessage(conversationId, message);
    void this.notifyPush(conversationId, message, senderId, recipients).catch((err) =>
      this.logger.warn(`push trigger failed: ${(err as Error).message}`),
    );
    return message;
  }
  /** Resolve (and cache) the AI user id for isAiReply enrichment. */
  private async resolveAiUserId(): Promise<string | undefined> {
    if (this.aiUserIdCache !== undefined) return this.aiUserIdCache ?? undefined;
    const id = await this.mention?.findAiUserId().catch(() => undefined);
    this.aiUserIdCache = id ?? null;
    return id;
  }
  /**
   * Resolve the sender's display name + conversation type, then hand
   * the new message to the push trigger. Any failure here (missing
   * user/conversation, notifications unwired) just means no push —
   * never an error for the sender.
   *
   * NO open-conversation suppression here (2026-12-09): the server
   * cannot tell foreground from background — a socket stays in room
   * `conversation:<id>` while the app is backgrounded or closed with
   * the chat left open, so dropping "viewers" swallowed exactly the
   * pushes the user asked for (notify even when out of the app with
   * the chat left open). The server always sends; the app suppresses
   * locally only while it is foreground on that chat (see
   * shouldSuppressForegroundPush in push_notification_service).
   */
  private async notifyPush(conversationId: string, message: Message, senderId: string, recipients: string[]): Promise<void> {
    if (!this.notifications || recipients.length === 0) return;
    const [sender, conv] = await Promise.all([
      this.users?.findById(senderId).catch(() => undefined),
      this.convs?.get(conversationId).catch(() => undefined),
    ]);
    await this.notifications.notifyNewMessage({
      conversationId,
      messageId: message.id,
      senderId,
      senderDisplayName: sender?.displayName,
      recipients,
      isE2ee: message.isE2eeEncrypted ?? false,
      type: message.type,
      content: message.content,
      conversationType: conv?.type as ConversationType | undefined,
    });
  }
  /**
   * Message history, latest-first paging (fix #5).
   *
   * - No `before`: the LATEST `limit` messages (the old oldest-first
   *   page hid every message past the first 50 once a conversation grew
   *   past the page size). The page is chronological within itself.
   * - `before` (a message id — the oldest id the client already has):
   *   the `limit` messages immediately before it, also chronological.
   *   An unknown `before` id, or one from another conversation, fails
   *   closed with 404 'Message not found' — the same convention as
   *   toggleReaction / toggleStar for a bad message id.
   * - `limit` clamps to 1–100 (API_SPEC §11.2: default 50, max 100).
   */
  async list(conversationId: string, limit = 50, viewerId?: string, before?: string): Promise<Message[]> {
    const safeLimit = Number.isFinite(limit) ? Math.min(100, Math.max(1, Math.floor(limit))) : 50;
    let cursor: { id: string; createdAt: Date } | undefined;
    if (before) {
      // Reliability round, item 8c: a malformed anchor id 404s here
      // instead of letting Pg throw a 500 on the uuid column.
      const anchor = await this.require(before);
      if (anchor.conversationId !== conversationId) throw new NotFoundException('Message not found');
      cursor = { id: anchor.id, createdAt: anchor.createdAt };
    }
    const messages = await this.repo.list(conversationId, safeLimit, cursor);
    const visible = await this.filterExpired(messages, conversationId);
    // Mark-read on fetch (fix round 2, item 7): opening / scrolling
    // the history advances the caller's last-read watermark to the
    // newest message just received, so the conversation's unreadCount
    // drops to 0. Best-effort and forward-only — a stale (paged-back)
    // fetch can never regress the watermark, and a marker failure
    // never fails history.
    if (viewerId && visible.length > 0) {
      try {
        await this.convs?.markReadUpTo?.(conversationId, viewerId, visible[visible.length - 1].createdAt);
      } catch {
        // Best-effort only.
      }
    }
    return this.enrichMany(visible, viewerId);
  }
  /**
   * Search message content across ALL conversations the user
   * participates in. Returns [] for an empty query. The caller can
   * never see messages from conversations they are not in.
   */
  async search(userId: string, query: string, limit = 50): Promise<Message[]> {
    if (!this.convs) throw new Error('Message search requires ConversationsService (not wired).');
    if (!normalizeArabicText(query)) return [];
    const convs = await this.convs.listForUser(userId);
    const results = await this.repo.search(query, convs.map((c) => c.id), limit);
    const timers = new Map(convs.filter((c) => c.disappearingSeconds).map((c) => [c.id, c.disappearingSeconds as number]));
    const visible = results.filter((m) => !this.isExpired(m, timers.get(m.conversationId)));
    return this.enrichMany(visible, userId);
  }
  async edit(id: string, senderId: string, content: string): Promise<Message> {
    const m = await this.require(id); if (m.senderId !== senderId) throw new ForbiddenException('Only the sender can edit');
    const updated = await this.repo.updateContent(id, content); if (!updated) throw new NotFoundException('Message not found');
    const message = await this.enrich(updated, senderId);
    this.realtime?.emitMessageEdited(m.conversationId, message);
    return message;
  }
  /**
   * Silent delete: soft-deletes the row (deleted_at set, content NULL)
   * and returns only {deleted: true, messageId} — never the row, never
   * a tombstone/placeholder. Clients remove the message live via the
   * `message:deleted` event.
   */
  async delete(id: string, senderId: string): Promise<{ deleted: boolean; messageId: string }> {
    const m = await this.require(id); if (m.senderId !== senderId) throw new ForbiddenException('Only the sender can delete');
    const updated = await this.repo.softDelete(id); if (!updated) throw new NotFoundException('Message not found');
    // A silently-deleted message loses its stars too, so it can never
    // resurface through the starred list. Best-effort: star cleanup
    // must never fail the delete itself.
    await this.starred?.removeStarsForMessage(id).catch((err) =>
      this.logger.warn(`star cleanup on delete failed: ${(err as Error).message}`),
    );
    this.realtime?.emitMessageDeleted(m.conversationId, id);
    return { deleted: true, messageId: id };
  }
  /**
   * Toggle one emoji reaction by the caller on a message (participant-
   * checked by the controller). Returns the message's grouped reactions
   * with `reactedByMe` flagged for the caller.
   */
  async toggleReaction(messageId: string, conversationId: string, userId: string, emoji: string): Promise<MessageReactionView[]> {
    const m = await this.require(messageId);
    if (m.conversationId !== conversationId) throw new NotFoundException('Message not found');
    if (!emoji || typeof emoji !== 'string') throw new BadRequestException('emoji is required');
    const groups = await this.repo.toggleReaction(messageId, userId, emoji);
    const views = this.toViews(groups, userId);
    this.realtime?.emitMessageReaction(conversationId, messageId, views);
    return views;
  }
  /**
   * Toggle one user's star on a message (participant-checked by the
   * controller, mirroring toggleReaction). 404 when the message is
   * missing or belongs to another conversation. Returns whether the
   * message is now starred.
   */
  async toggleStar(messageId: string, conversationId: string, userId: string): Promise<{ starred: boolean; messageId: string }> {
    const m = await this.require(messageId);
    if (m.conversationId !== conversationId) throw new NotFoundException('Message not found');
    if (!this.starred) throw new Error('Starred messages are not configured (no starred repository wired).');
    const starred = await this.starred.toggleStar(userId, messageId, conversationId);
    return { starred, messageId };
  }
  /**
   * The caller's starred messages, newest starred first, with the
   * sender's display name and the conversation title resolved when the
   * user / conversation stores are wired (both are optional — when a
   * store is missing the id is returned and the name is omitted, so the
   * app can resolve it). limit defaults to 50, clamps to 1–100; offset
   * defaults to 0. `q` filters by message content.
   */
  async listStarred(userId: string, opts: { limit?: number; offset?: number; q?: string } = {}): Promise<{ items: StarredMessageItem[]; total: number }> {
    if (!this.starred) throw new Error('Starred messages are not configured (no starred repository wired).');
    const limit = Math.min(100, Math.max(1, opts.limit ?? 50));
    const offset = Math.max(0, opts.offset ?? 0);
    const { items, total } = await this.starred.listStarred(userId, { limit, offset, q: opts.q });
    const out: StarredMessageItem[] = [];
    for (const { message, starredAt } of items) {
      const [sender, conv] = await Promise.all([
        this.users?.findById(message.senderId).catch(() => undefined),
        this.convs?.get(message.conversationId).catch(() => undefined),
      ]);
      out.push({
        id: message.id,
        conversationId: message.conversationId,
        conversationTitle: conv?.title,
        senderId: message.senderId,
        senderDisplayName: sender?.displayName,
        type: message.type,
        content: message.content,
        createdAt: message.createdAt,
        starredAt,
      });
    }
    return { items: out, total };
  }
  /**
   * Fix round 3 — membership gate for markRead / markDelivered
   * (defence in depth behind the controller's assertMember, same
   * pattern as getReceipts): the message is loaded first (404 when
   * missing / malformed), then a non-participant gets 403. Skipped
   * when no conversations service is wired (older manual
   * constructions), exactly like getReceipts.
   */
  private async assertParticipant(conversationId: string, userId: string): Promise<void> {
    if (this.convs && !(await this.convs.isParticipant(conversationId, userId))) {
      throw new ForbiddenException('Not a participant of this conversation');
    }
  }
  async markRead(id: string, userId: string): Promise<Message> {
    const m = await this.require(id);
    await this.assertParticipant(m.conversationId, userId);
    const updated = await this.repo.addReader(id, userId); if (!updated) throw new NotFoundException('Message not found');
    await this.deliveries.markRead(id, userId);
    return this.enrich(updated, userId);
  }
  /** Mark a message delivered to a participant (does not imply read). */
  async markDelivered(id: string, userId: string): Promise<MessageDelivery | undefined> {
    const m = await this.require(id);
    await this.assertParticipant(m.conversationId, userId);
    return this.deliveries.markDelivered(id, userId);
  }
  /**
   * Per-participant delivery/read status for a message. The caller must
   * be a participant of the message's conversation; otherwise 403.
   * Returns the delivery rows plus the durable `readBy` list, so a
   * caller can always see who read the message even if the in-memory
   * delivery rows were lost on restart.
   */
  async getReceipts(id: string, requesterId: string): Promise<{ messageId: string; readBy: string[]; deliveries: MessageDelivery[] }> {
    const m = await this.require(id);
    if (this.convs && !(await this.convs.isParticipant(m.conversationId, requesterId))) {
      throw new ForbiddenException('Not a participant of this conversation');
    }
    return { messageId: m.id, readBy: m.readBy, deliveries: await this.deliveries.listForMessage(id) };
  }
  queueForOffline(recipientId: string, message: Message): Promise<void> { return this.queue.enqueue(recipientId, message); }
  /**
   * Drain the offline queue, re-checking every queued message against
   * the repository first: a message deleted (or expired) after it was
   * queued is dropped here and never delivered later. The current row
   * is returned, not the stale queued copy (so edits are reflected).
   */
  async drainOfflineQueue(recipientId: string): Promise<Message[]> {
    const queued = await this.queue.drain(recipientId);
    const out: Message[] = [];
    for (const q of queued) {
      const current = await this.repo.findById(q.id);
      if (!current || current.deletedAt) continue;
      if (await this.isExpiredForConversation(current)) continue;
      out.push(current);
    }
    return out;
  }
  queuedForOffline(recipientId: string): Promise<number> { return this.queue.size(recipientId); }
  /**
   * Disappearing-message sweep: soft-deletes (same silent soft-delete
   * as a manual delete) up to EXPIRY_SWEEP_BATCH messages per timed
   * conversation whose created_at + timer has passed. Returns how many
   * messages were deleted. Runs every 5 minutes from onModuleInit and
   * is also callable directly (tests, manual runs).
   */
  async deleteExpiredMessages(now = new Date()): Promise<number> {
    if (!this.convs) return 0;
    const timers = await this.convs.listDisappearingTimers();
    let total = 0;
    for (const t of timers) {
      const cutoff = new Date(now.getTime() - t.seconds * 1000);
      total += await this.repo.deleteExpiredForConversation(t.conversationId, cutoff, EXPIRY_SWEEP_BATCH);
    }
    if (total > 0) this.logger.log(`disappearing-message sweep deleted ${total} expired message(s)`);
    return total;
  }
  /** Enrich one message with its reactions (for `viewerId`) + quote. */
  private async enrich(message: Message, viewerId?: string): Promise<Message> {
    const [enriched] = await this.enrichMany([message], viewerId);
    return enriched;
  }
  /** Enrich many messages: one batched reactions query + one batched stars query + cached quote lookups. */
  private async enrichMany(messages: Message[], viewerId?: string): Promise<Message[]> {
    if (messages.length === 0) return [];
    const reactionsById = await this.repo.reactionsForMany(messages.map((m) => m.id));
    // Batched star state for the viewer; when no starred store is wired
    // (older unit tests) every message defaults to starredByMe: false —
    // enrichment never throws.
    let starsById = new Map<string, boolean>();
    if (viewerId && this.starred) {
      starsById = await this.starred.starredIdsFor(viewerId, messages.map((m) => m.id)).catch(() => new Map<string, boolean>());
    }
    const quoteCache = new Map<string, Message | undefined>();
    const mediaUrls = await this.resolveMediaUrls(messages);
    // AI badge flag: one cached lookup per enrichment batch (the AI
    // user id resolves once per process; the mention path sets the
    // cache when it delivers, so it never goes stale).
    const aiUserId = await this.resolveAiUserId();
    const out: Message[] = [];
    for (const m of messages) {
      const groups = reactionsById.get(m.id) ?? [];
      out.push({ ...m, mediaUrl: mediaUrls.get(m.id), reactions: this.toViews(groups, viewerId), replyTo: await this.resolveReplyTo(m, quoteCache), starredByMe: starsById.get(m.id) ?? false, isAiReply: aiUserId !== undefined && m.senderId === aiUserId });
    }
    return out;
  }
  /**
   * Fresh presigned GET URL per message that carries a mediaId (the
   * viewer is always a participant for list/send/search). Null when the
   * asset is missing / not ready (or S3 is unconfigured — no fake URL);
   * messages without a mediaId get no entry, so `mediaUrl` stays
   * undefined for them. When no MediaService is wired (older unit
   * tests) every media message resolves to null.
   */
  private async resolveMediaUrls(messages: Message[]): Promise<Map<string, string | null>> {
    const out = new Map<string, string | null>();
    for (const m of messages) {
      if (!m.mediaId) continue;
      if (!this.media) { out.set(m.id, null); continue; }
      const asset = await this.media.findAssetById(m.mediaId).catch(() => undefined);
      out.set(m.id, asset && asset.status === 'ready' ? await this.media.presignedGetUrl(asset) : null);
    }
    return out;
  }
  private toViews(groups: MessageReaction[], viewerId?: string): MessageReactionView[] {
    return groups.map((g) => ({ ...g, reactedByMe: !!viewerId && g.userIds.includes(viewerId) }));
  }
  /**
   * Resolve a message's quote. Null when there is no replyToId, when the
   * original is missing, soft-deleted, or belongs to another
   * conversation — deleted content is never surfaced, not even as a quote.
   */
  private async resolveReplyTo(m: Message, cache: Map<string, Message | undefined>): Promise<QuotedMessage | null> {
    if (!m.replyToId) return null;
    // Reliability round, item 8c: a malformed replyToId can never be a
    // message — the quote resolves to null instead of letting Pg throw
    // a 500 on the uuid column during enrichment (send / list).
    if (!UUID_RE.test(m.replyToId)) return null;
    if (!cache.has(m.replyToId)) cache.set(m.replyToId, await this.repo.findById(m.replyToId));
    const orig = cache.get(m.replyToId);
    if (!orig || orig.deletedAt || orig.conversationId !== m.conversationId) return null;
    return { id: orig.id, senderId: orig.senderId, content: orig.content ?? '' };
  }
  /** True when the message is past its conversation's disappearing timer. */
  private isExpired(m: Message, seconds?: number | null): boolean {
    if (!seconds) return false;
    return m.createdAt.getTime() + seconds * 1000 <= Date.now();
  }
  /** Read-time expiry defence for one conversation (list + drain). */
  private async filterExpired(messages: Message[], conversationId: string): Promise<Message[]> {
    if (!this.convs || messages.length === 0) return messages;
    let seconds: number | null = null;
    try { seconds = (await this.convs.get(conversationId)).disappearingSeconds ?? null; } catch { return messages; }
    if (!seconds) return messages;
    return messages.filter((m) => !this.isExpired(m, seconds));
  }
  private async isExpiredForConversation(m: Message): Promise<boolean> {
    if (!this.convs) return false;
    try { return this.isExpired(m, (await this.convs.get(m.conversationId)).disappearingSeconds ?? null); } catch { return false; }
  }
  /**
   * Load a message or 404. A non-UUID id 404s here instead of letting
   * Pg throw a 500 on the uuid column (reliability round, item 8c).
   */
  private async require(id: string): Promise<Message> {
    if (!UUID_RE.test(id)) throw new NotFoundException('Message not found');
    const m = await this.repo.findById(id); if (!m) throw new NotFoundException('Message not found'); return m;
  }
}
