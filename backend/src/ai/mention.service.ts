/**
 * BlablaX — @AI mention service (AI round, part 1).
 *
 * One shared assistant answers inside ANY conversation (DM or group)
 * when a message mentions "@AI" (or starts with "/ai"). The reply is
 * a first-class message from a real system user row
 * (ai@blablax.local, "BlablaX AI") — see the sender decision below —
 * and it counts against the triggering user's free-tier daily quota
 * (50/day) through gateway.chatFreeTier.
 *
 * Sender decision (evidence: backend/migrations/001_init.sql):
 * `messages.sender_id` is `UUID REFERENCES users(id) ON DELETE SET
 * NULL` — nullable, but FK-bound. A fabricated UUID would violate
 * the FK on Postgres, and a new migration is out of scope for this
 * round, so the assistant is a real users row, found by email and
 * created on first use (find-or-create with a re-read on a unique
 * race). Its displayName ("BlablaX AI") is what clients show, and
 * MessagesService flags its messages with `isAiReply` for the badge.
 *
 * E2EE boundary: E2EE is design-only today — every stored message
 * has is_e2ee_encrypted = false — so all current conversations are
 * treated as non-encrypted, and the system prompt says so plainly.
 * When a real E2EE flag arrives, the reply is refused with an honest
 * note unless the user explicitly authorised AI access for that
 * conversation (no such authorisation exists yet, so refusal is the
 * only path today).
 *
 * Token budget (Groq free plan: 4096 tokens per request): the last
 * 20 messages are truncated to 2500 prompt tokens and the reply is
 * capped at 800 completion tokens, so prompt + completion stay under
 * the limit even on a long conversation.
 *
 * Failures are honest, never silent: quota / unknown-model / E2EE /
 * provider failures raise MentionRefusalError carrying the short
 * note MessagesService posts as a SYSTEM message instead of a reply.
 * Nothing is ever faked.
 */
import { Inject, Injectable, Logger, Optional } from '@nestjs/common';
import { AiGatewayService, FreeTierDailyCapExceededError } from './ai-gateway.service';
import { truncateHistory } from './free-tier';
import type { AiMessage } from './providers/provider.interface';
import { USER_REPOSITORY, UserRepository } from '../database/repositories';
import type { Message } from '../messages/messages.service';
import {
  AI_ASSISTANT_DISPLAY_NAME,
  AI_ASSISTANT_EMAIL,
  MENTION_ALLOWED_MODELS,
  MENTION_MAX_PROMPT_TOKENS,
  MENTION_MAX_RESPONSE_TOKENS,
  resolveMentionModel,
} from './mention';

/** User-facing refusal: the note posted instead of an AI reply. */
export class MentionRefusalError extends Error {
  constructor(public readonly note: string) {
    super(note);
    this.name = 'MentionRefusalError';
  }
}

export interface MentionReplyInput {
  userId: string;
  conversationId: string;
  /** Last ~20 messages, chronological (repo.list), trigger included. */
  history: Message[];
  /** Parsed prompt (mention + model token already removed). */
  prompt: string;
  /** Canonical model id the user asked for, if any. */
  requestedModel?: string;
  /** True when the trigger message is E2EE-encrypted. */
  isE2ee?: boolean;
  /** Resolved AI user id (the reply sender). */
  aiUserId: string;
}

/** Minimal gateway shape the mention service needs. */
export interface MentionGateway {
  chatFreeTier(
    req: { model: string; messages: AiMessage[]; maxTokens?: number },
    ctx: { userId: string; conversationId?: string },
    opts?: { startModel?: string; arabicHeavy?: boolean },
  ): Promise<{ content: string; model: string }>;
}

/** What generateReply returns: the reply text + the model id that actually served it (failover-aware). */
export interface MentionReplyResult {
  content: string;
  model: string;
}

const MENTION_SYSTEM_PROMPT =
  'You are BlablaX AI, a helpful assistant answering inside a BlablaX chat (DM or group). ' +
  'Answer in the language the user writes in (Arabic or English). Keep replies concise and directly useful. ' +
  'This conversation is not end-to-end encrypted, and everyone in it can see that an AI assistant reads and replies here.';

@Injectable()
export class MentionService {
  private readonly logger = new Logger(MentionService.name);
  private aiUserIdCache: string | undefined;

  constructor(
    @Optional() @Inject(AiGatewayService) private readonly gateway?: MentionGateway,
    @Optional() @Inject(USER_REPOSITORY) private readonly users?: UserRepository,
  ) {}

  /**
   * The AI assistant's user id, creating the row on first use.
   * Undefined when no user repository is wired (the hook then skips
   * the mention entirely — sending is never affected).
   */
  async getAiUserId(): Promise<string | undefined> {
    if (this.aiUserIdCache) return this.aiUserIdCache;
    if (!this.users) return undefined;
    const existing = await this.users.findByEmail(AI_ASSISTANT_EMAIL).catch(() => undefined);
    if (existing) {
      this.aiUserIdCache = existing.id;
      return existing.id;
    }
    try {
      const created = await this.users.create({
        email: AI_ASSISTANT_EMAIL,
        displayName: AI_ASSISTANT_DISPLAY_NAME,
      });
      this.aiUserIdCache = created.id;
      return created.id;
    } catch (err) {
      // Lost a create race (unique email): re-read the winner.
      const winner = await this.users.findByEmail(AI_ASSISTANT_EMAIL).catch(() => undefined);
      if (winner) {
        this.aiUserIdCache = winner.id;
        return winner.id;
      }
      this.logger.warn(`could not create the AI assistant user: ${(err as Error).message}`);
      return undefined;
    }
  }

  /** Read-only lookup for the enrichment path — never creates the row. */
  async findAiUserId(): Promise<string | undefined> {
    if (this.aiUserIdCache) return this.aiUserIdCache;
    if (!this.users) return undefined;
    const existing = await this.users.findByEmail(AI_ASSISTANT_EMAIL).catch(() => undefined);
    if (existing) this.aiUserIdCache = existing.id;
    return existing?.id;
  }

  /** Generate one @AI reply, or throw a MentionRefusalError with the note to post. Returns the reply text plus the model id that actually served it (the failover model when the requested one could not serve — the caller reports this id, never the requested one). */
  async generateReply(input: MentionReplyInput): Promise<MentionReplyResult> {
    if (input.isE2ee) {
      throw new MentionRefusalError(
        'This conversation is end-to-end encrypted, so the AI assistant cannot read it. ' +
          'AI replies need your explicit permission for encrypted chats.',
      );
    }
    if (input.requestedModel && !resolveMentionModel(input.requestedModel)) {
      throw new MentionRefusalError(
        `Model "${input.requestedModel}" is not in the free list. ` +
          `Free models: ${MENTION_ALLOWED_MODELS.join(', ')}.`,
      );
    }
    if (!this.gateway) {
      throw new MentionRefusalError(
        'The AI assistant is not configured on this server yet. Please try again later.',
      );
    }
    const messages = this.buildMessages(input);
    // Empty-reply incident (2026-12-09): the assistant twice posted
    // "The AI assistant returned an empty reply" (11:10:56Z and
    // 11:13:26Z), and the immediate retry then worked. Likely cause:
    // the provider occasionally answers 200 with empty content (an
    // empty stream, a content-filtered reply, or maxTokens exhausted
    // before the first token), and the gateway returns that as a
    // success instead of failing over — so the empty check below is
    // the only place it surfaces. It was not reproducible on demand
    // (no live key in this environment to force it), so the fix is
    // one automatic retry on an empty reply: if the retry also comes
    // back empty, the honest note is posted as before. The retry
    // reuses the same gateway call, so it can count twice against the
    // daily cap — negligible on a rare empty reply, and still cheaper
    // than making the user retry by hand.
    for (let attempt = 1; attempt <= 2; attempt++) {
      try {
        const response = await this.gateway.chatFreeTier(
          {
            model: input.requestedModel ?? 'qwen/qwen3.8-27b',
            messages,
            maxTokens: MENTION_MAX_RESPONSE_TOKENS,
          },
          { userId: input.userId, conversationId: input.conversationId },
          input.requestedModel ? { startModel: input.requestedModel } : undefined,
        );
        const content = (response.content ?? '').trim();
        // The serving model: the gateway reports the model that
        // really answered (response.model); the fallback only covers
        // stub gateways in tests that return content alone.
        const model = response.model ?? input.requestedModel ?? 'qwen/qwen3.8-27b';
        if (content) return { content, model };
        this.logger.warn(
          `@AI reply was empty for user ${input.userId} (attempt ${attempt}/2, model ${input.requestedModel ?? 'default'}); retrying once.`,
        );
      } catch (err) {
        if (err instanceof FreeTierDailyCapExceededError) {
          throw new MentionRefusalError(
            `Daily free AI limit reached (${err.used}/${err.limit} today). It resets at midnight UTC.`,
          );
        }
        this.logger.warn(`@AI reply failed for user ${input.userId}: ${(err as Error).message}`);
        throw new MentionRefusalError('The AI assistant could not reply right now. Please try again later.');
      }
    }
    throw new MentionRefusalError('The AI assistant returned an empty reply. Please try again.');
  }

  /**
   * System prompt + last-20 context + parsed prompt as the final
   * turn. The trigger message itself is excluded from history (its
   * parsed prompt replaces it), and the AI's own earlier turns map
   * to the assistant role. Truncated to the prompt budget.
   */
  private buildMessages(input: MentionReplyInput): AiMessage[] {
    const triggerId = input.history.length > 0 ? input.history[input.history.length - 1]?.id : undefined;
    const context = input.history.filter((m) => m.id !== triggerId && m.type === 'text' && m.content?.trim());
    const messages: AiMessage[] = [{ role: 'system', content: MENTION_SYSTEM_PROMPT }];
    for (const m of context) {
      messages.push({
        role: m.senderId === input.aiUserId ? 'assistant' : 'user',
        content: m.content as string,
      });
    }
    messages.push({ role: 'user', content: input.prompt });
    return truncateHistory(messages, MENTION_MAX_PROMPT_TOKENS);
  }
}
