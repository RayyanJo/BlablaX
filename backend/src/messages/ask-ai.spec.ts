/**
 * Private @AI Q&A spec (fix round, 2026-12-09): MessagesService.askAi
 * behind POST /conversations/:id/ask-ai.
 *
 * Same generation path as the @AI mention reply (real MentionService
 * with a stubbed gateway — no live provider), persists NOTHING,
 * participant-only, citations from the token-based retrieval.
 */
import { ForbiddenException, NotFoundException } from '@nestjs/common';
import { MessagesService } from './messages.service';
import { MessageType } from './dto';
import { MentionService, MentionRefusalError } from '../ai/mention.service';
import { InMemoryMessageRepository } from '../database/in-memory-repositories';
import { InMemoryOfflineQueueStore } from '../database/offline-queue-store';

const AI_ID = 'u-ai';

function realMention() {
  const gatewayCalls: any[] = [];
  const gateway = {
    chatFreeTier: async (req: any, ctx: any, opts?: any) => {
      gatewayCalls.push({ req, ctx, opts });
      return { content: 'AI reply here.', model: 'qwen/qwen3.8-27b' };
    },
  };
  const users = {
    findByEmail: async () => ({ id: AI_ID, email: 'ai@blablax.local', displayName: 'BlablaX AI' }),
    create: async () => {
      throw new Error('should not create the AI user in this test');
    },
  };
  return { mention: new MentionService(gateway as never, users as never), gatewayCalls };
}

function stubConvs() {
  return {
    get: async (id: string, viewerId?: string) => {
      if (id !== 'c1') throw new NotFoundException('Conversation not found');
      if (viewerId !== undefined && viewerId !== 'u1' && viewerId !== 'u2') {
        throw new ForbiddenException('Not a participant');
      }
      return {
        id: 'c1',
        type: 'group',
        title: 'Test',
        participants: [{ userId: 'u1' }, { userId: 'u2' }],
        createdBy: 'u1',
        createdAt: new Date(),
      };
    },
    clearArchivedForConversationExcept: async () => undefined,
  };
}

function setup() {
  const repo = new InMemoryMessageRepository();
  const queue = new InMemoryOfflineQueueStore();
  const { mention, gatewayCalls } = realMention();
  const s = new MessagesService(
    repo,
    queue,
    stubConvs() as never,
    undefined,
    undefined,
    undefined,
    undefined,
    undefined,
    undefined,
    mention as never,
  );
  return { repo, s, mention, gatewayCalls };
}

describe('MessagesService.askAi (private @AI Q&A)', () => {
  it('answers with reply + citations and persists NO message', async () => {
    const { repo, s, gatewayCalls } = setup();
    const seed = await s.send('c1', 'u1', MessageType.TEXT, 'قررنا نروح عالمطعم يوم الجمعة', undefined, undefined, ['u1', 'u2']);
    const before = await s.list('c1', 50, 'u1');
    const result = await s.askAi('u1', 'c1', 'متى نروح على المطعم؟');
    expect(result.reply).toBe('AI reply here.');
    // The answer names the model that actually served it.
    expect(result.model).toBe('qwen/qwen3.8-27b');
    // The question's tokens (نروح / المطعم) match the seeded message.
    expect(result.citations.length).toBeGreaterThanOrEqual(1);
    expect(result.citations[0].messageId).toBe(seed.id);
    expect(result.citations[0].content).toMatch(/المطعم/);
    // The generation went through the mention path (last-20 history).
    expect(gatewayCalls).toHaveLength(1);
    // Nothing was persisted: no user message, no AI message.
    const after = await s.list('c1', 50, 'u1');
    expect(after).toHaveLength(before.length);
    expect(after.map((m) => m.id)).toEqual(before.map((m) => m.id));
    expect(repo).toBeDefined();
  });

  it('matches a differently-phrased question via Arabic stemming + synonyms (Instinct case)', async () => {
    const { s } = setup();
    // The message phrases the decision with "اتفقنا", the question
    // with "قررنا" — different words, same decision. Before fix
    // round 3 the token match missed and citations came back empty.
    const seed = await s.send('c1', 'u1', MessageType.TEXT, 'اتفقنا نروح عالمطعم يوم الجمعة', undefined, undefined, ['u1', 'u2']);
    const result = await s.askAi('u1', 'c1', 'شو قررنا؟');
    expect(result.reply).toBe('AI reply here.');
    expect(result.citations.length).toBeGreaterThanOrEqual(1);
    expect(result.citations[0].messageId).toBe(seed.id);
    expect(result.citations[0].content).toMatch(/المطعم/);
  });

  it('falls back to the most recent messages when nothing matches (fix round 3)', async () => {
    const { s, gatewayCalls } = setup();
    const older = await s.send('c1', 'u1', MessageType.TEXT, 'قررنا نروح عالمطعم يوم الجمعة', undefined, undefined, ['u1', 'u2']);
    const newer = await s.send('c1', 'u2', MessageType.TEXT, 'اشترينا تذاكر السينما أمس', undefined, undefined, ['u1', 'u2']);
    // No token of this question matches either seeded message.
    const result = await s.askAi('u1', 'c1', 'شو لون الفيل البنفسجي؟');
    expect(result.reply).toBe('AI reply here.');
    // Fallback citations: non-empty, newest first.
    expect(result.citations.length).toBeGreaterThanOrEqual(1);
    expect(result.citations[0].messageId).toBe(newer.id);
    expect(result.citations[0].content).toMatch(/السينما/);
    expect(result.citations.map((c) => c.messageId)).toContain(older.id);
    // The model got the wider last-50 history window (not last-20):
    // the gateway request carries the seeded messages as context
    // (buildMessages drops only the last one as the trigger).
    expect(gatewayCalls).toHaveLength(1);
    const reqMessages = (gatewayCalls[0].req as { messages?: Array<{ content?: string }> }).messages ?? [];
    expect(reqMessages.some((m) => m.content?.includes('عالمطعم'))).toBe(true);
  });

  it('fallback widens the model history to the last 50 (not 20)', async () => {
    const { s, gatewayCalls } = setup();
    // 25 messages, none matching the question's tokens.
    for (let i = 1; i <= 25; i++) {
      await s.send('c1', 'u1', MessageType.TEXT, `رسالة رقم ${i} عن الطقس`, undefined, undefined, ['u1', 'u2']);
    }
    const result = await s.askAi('u1', 'c1', 'شو لون الفيل البنفسجي؟');
    expect(result.reply).toBe('AI reply here.');
    // Fallback citations: the 3 newest.
    expect(result.citations).toHaveLength(3);
    expect(result.citations[0].content).toMatch(/رسالة رقم 25/);
    // The gateway saw ALL 25 messages — a last-20 window would have
    // dropped the first five (buildMessages drops only the newest
    // one as the trigger, so #24 is the newest context message).
    const reqMessages = (gatewayCalls[0].req as { messages?: Array<{ content?: string }> }).messages ?? [];
    expect(reqMessages.some((m) => m.content?.includes('رسالة رقم 1 '))).toBe(true);
    expect(reqMessages.some((m) => m.content?.includes('رسالة رقم 24'))).toBe(true);
  });
  it('refuses a non-member with 403 and an unknown conversation with 404', async () => {
    const { s } = setup();
    await expect(s.askAi('u3', 'c1', 'hi')).rejects.toBeInstanceOf(ForbiddenException);
    await expect(s.askAi('u1', 'missing', 'hi')).rejects.toBeInstanceOf(NotFoundException);
  });

  it('rejects an empty prompt with 400', async () => {
    const { s } = setup();
    await expect(s.askAi('u1', 'c1', '   ')).rejects.toThrow(/prompt is required/);
  });

  it('refuses an E2EE conversation like the mention path (no gateway call)', async () => {
    const { repo, s, gatewayCalls } = setup();
    const seed = await s.send('c1', 'u1', MessageType.TEXT, 'secret plan', undefined, undefined, ['u1', 'u2']);
    // E2EE is design-only today: flip the stored row to simulate it.
    (await repo.findById(seed.id))!.isE2eeEncrypted = true;
    await expect(s.askAi('u1', 'c1', 'what is the plan?')).rejects.toBeInstanceOf(MentionRefusalError);
    await expect(s.askAi('u1', 'c1', 'what is the plan?')).rejects.toThrow(/end-to-end encrypted/);
    expect(gatewayCalls).toHaveLength(0);
  });

  it('refuses an unknown model instead of silently serving another one', async () => {
    const { s } = setup();
    await expect(s.askAi('u1', 'c1', 'hi', 'gpt-4o')).rejects.toThrow(/not in the free list/);
  });

  it('accepts a free-tier model alias and passes it as the chain start', async () => {
    const { s, gatewayCalls } = setup();
    const result = await s.askAi('u1', 'c1', 'hi', 'qwen');
    expect(result.reply).toBe('AI reply here.');
    // The raw alias is passed through (same as the mention path);
    // the gateway's free-tier chain resolves it to the canonical id.
    expect((gatewayCalls[0].opts as { startModel?: string }).startModel).toBe('qwen');
  });
});
