/**
 * MentionService spec (AI round, part 1): @AI replies via the
 * free-tier gateway. The gateway and the user store are stubbed —
 * no live provider is ever called here.
 */
import { MentionService, MentionRefusalError } from './mention.service';
import { AI_ASSISTANT_EMAIL } from './mention';
import { FreeTierDailyCapExceededError } from './ai-gateway.service';
import { MessageType } from '../messages/dto';
import type { Message } from '../messages/messages.service';

function msg(id: string, senderId: string, content: string): Message {
  return {
    id,
    conversationId: 'c1',
    senderId,
    type: MessageType.TEXT,
    content,
    createdAt: new Date(),
    readBy: [senderId],
  };
}

function stubUsers(existing?: { id: string; email: string; displayName: string }) {
  const store = new Map<string, { id: string; email: string; displayName: string }>();
  if (existing) store.set(existing.email, existing);
  return {
    store,
    findByEmail: async (email: string) => store.get(email),
    create: async (data: { email: string; displayName: string }) => {
      const row = { id: `u-${store.size + 1}`, ...data };
      store.set(data.email, row);
      return row;
    },
  };
}

function stubGateway(reply = 'Hello from the AI.') {
  const calls: Array<{ req: unknown; ctx: unknown; opts: unknown }> = [];
  return {
    calls,
    chatFreeTier: async (req: any, ctx: any, opts?: any) => {
      calls.push({ req, ctx, opts });
      return {
        model: 'qwen/qwen3.8-27b',
        provider: 'groq',
        content: reply,
        toolCalls: [],
        usage: { promptTokens: 10, completionTokens: 5, totalTokens: 15 },
        failoverUsed: false,
        finishReason: 'stop' as const,
      };
    },
  };
}

describe('MentionService', () => {
  it('creates (once) and reuses a real AI user row for the reply sender', async () => {
    const users = stubUsers();
    const svc = new MentionService(stubGateway() as never, users as never);
    const id1 = await svc.getAiUserId();
    const id2 = await svc.getAiUserId();
    expect(id1).toBeTruthy();
    expect(id1).toBe(id2);
    expect(users.store.get(AI_ASSISTANT_EMAIL)?.displayName).toBe('BlablaX AI');
    expect(users.store.size).toBe(1); // created once, then reused
  });

  it('findAiUserId never creates the row (read path stays side-effect free)', async () => {
    const users = stubUsers();
    const svc = new MentionService(stubGateway() as never, users as never);
    expect(await svc.findAiUserId()).toBeUndefined();
    expect(users.store.size).toBe(0);
    await svc.getAiUserId();
    expect(await svc.findAiUserId()).toBe(users.store.get(AI_ASSISTANT_EMAIL)?.id);
  });

  it('generates a reply from the last-20 context with a capped prompt', async () => {
    const gw = stubGateway('The answer is 42.');
    const users = stubUsers({ id: 'u-ai', email: AI_ASSISTANT_EMAIL, displayName: 'BlablaX AI' });
    const svc = new MentionService(gw as never, users as never);
    const history = [
      msg('m1', 'u1', 'hello'),
      msg('m2', 'u-ai', 'hi there'),
      msg('m3', 'u1', '@AI what is the answer?'),
    ];
    const reply = await svc.generateReply({
      userId: 'u1',
      conversationId: 'c1',
      history,
      prompt: 'what is the answer?',
      aiUserId: 'u-ai',
    });
    expect(reply.content).toBe('The answer is 42.');
    // The result names the model that actually served the reply.
    expect(reply.model).toBe('qwen/qwen3.8-27b');
    expect(gw.calls).toHaveLength(1);
    const req = gw.calls[0].req as { model: string; messages: Array<{ role: string; content: string }>; maxTokens?: number };
    // The trigger message is replaced by the parsed prompt as the last
    // turn (the raw "@AI ..." text is not sent twice).
    expect(req.messages[req.messages.length - 1]).toEqual({ role: 'user', content: 'what is the answer?' });
    // The AI's own earlier turn maps to the assistant role.
    expect(req.messages.some((m) => m.role === 'assistant' && m.content === 'hi there')).toBe(true);
    // Response length is capped so prompt + completion stay under the
    // Groq free-plan per-request limit (4096 tokens).
    expect(req.maxTokens).toBeLessThanOrEqual(800);
    expect(gw.calls[0].ctx).toMatchObject({ userId: 'u1', conversationId: 'c1' });
  });

  it('passes an explicitly requested free-tier model as the chain start', async () => {
    const gw = stubGateway();
    const svc = new MentionService(gw as never, stubUsers() as never);
    await svc.generateReply({
      userId: 'u1',
      conversationId: 'c1',
      history: [],
      prompt: 'hi',
      requestedModel: 'openai/gpt-oss-120b',
      aiUserId: 'u-ai',
    });
    expect((gw.calls[0].opts as { startModel?: string }).startModel).toBe('openai/gpt-oss-120b');
  });

  it('refuses a model outside the free tier with an honest note (no call)', async () => {
    const gw = stubGateway();
    const svc = new MentionService(gw as never, stubUsers() as never);
    await expect(
      svc.generateReply({
        userId: 'u1',
        conversationId: 'c1',
        history: [],
        prompt: 'hi',
        requestedModel: 'gpt-4o',
        aiUserId: 'u-ai',
      }),
    ).rejects.toBeInstanceOf(MentionRefusalError);
    await expect(
      svc.generateReply({
        userId: 'u1',
        conversationId: 'c1',
        history: [],
        prompt: 'hi',
        requestedModel: 'gpt-4o',
        aiUserId: 'u-ai',
      }),
    ).rejects.toThrow(/qwen|gpt-oss/i);
    expect(gw.calls).toHaveLength(0);
  });

  it('refuses E2EE conversations without explicit authorisation (no call)', async () => {
    const gw = stubGateway();
    const svc = new MentionService(gw as never, stubUsers() as never);
    await expect(
      svc.generateReply({
        userId: 'u1',
        conversationId: 'c1',
        history: [],
        prompt: 'hi',
        isE2ee: true,
        aiUserId: 'u-ai',
      }),
    ).rejects.toThrow(/encrypt/i);
    expect(gw.calls).toHaveLength(0);
  });

  it('turns a spent daily quota into an honest refusal (no silent failure)', async () => {
    const gw = stubGateway();
    gw.chatFreeTier = async () => {
      throw new FreeTierDailyCapExceededError(50, 50);
    };
    const svc = new MentionService(gw as never, stubUsers() as never);
    await expect(
      svc.generateReply({ userId: 'u1', conversationId: 'c1', history: [], prompt: 'hi', aiUserId: 'u-ai' }),
    ).rejects.toBeInstanceOf(MentionRefusalError);
    await expect(
      svc.generateReply({ userId: 'u1', conversationId: 'c1', history: [], prompt: 'hi', aiUserId: 'u-ai' }),
    ).rejects.toThrow(/50.*today|daily limit/i);
  });

  it('turns a provider failure into an honest refusal, never a fake reply', async () => {
    const gw = stubGateway();
    gw.chatFreeTier = async () => {
      throw new Error('All free-tier AI providers failed');
    };
    const svc = new MentionService(gw as never, stubUsers() as never);
    await expect(
      svc.generateReply({ userId: 'u1', conversationId: 'c1', history: [], prompt: 'hi', aiUserId: 'u-ai' }),
    ).rejects.toBeInstanceOf(MentionRefusalError);
  });

  it('refuses clearly when no gateway is wired', async () => {
    const svc = new MentionService(undefined, stubUsers() as never);
    await expect(
      svc.generateReply({ userId: 'u1', conversationId: 'c1', history: [], prompt: 'hi', aiUserId: 'u-ai' }),
    ).rejects.toBeInstanceOf(MentionRefusalError);
  });

  it('retries once on an empty reply, then answers (2026-12-09 empty-reply incident)', async () => {
    const gw = stubGateway();
    let calls = 0;
    gw.chatFreeTier = async (req: any, ctx: any, opts?: any) => {
      calls += 1;
      return {
        model: 'qwen/qwen3.8-27b',
        provider: 'groq',
        content: calls === 1 ? '   ' : 'Here is the answer.',
        toolCalls: [],
        usage: { promptTokens: 10, completionTokens: 5, totalTokens: 15 },
        failoverUsed: false,
        finishReason: 'stop' as const,
      };
    };
    const svc = new MentionService(gw as never, stubUsers() as never);
    const reply = await svc.generateReply({ userId: 'u1', conversationId: 'c1', history: [], prompt: 'hi', aiUserId: 'u-ai' });
    expect(reply.content).toBe('Here is the answer.');
    expect(reply.model).toBe('qwen/qwen3.8-27b');
    expect(calls).toBe(2);
  });

  it('refuses honestly only after the empty-reply retry also comes back empty', async () => {
    const gw = stubGateway('');
    const svc = new MentionService(gw as never, stubUsers() as never);
    await expect(
      svc.generateReply({ userId: 'u1', conversationId: 'c1', history: [], prompt: 'hi', aiUserId: 'u-ai' }),
    ).rejects.toThrow(/empty reply/);
    expect(gw.calls).toHaveLength(2);
  });

  it('truncates a long history to the prompt budget', async () => {
    const gw = stubGateway();
    const svc = new MentionService(gw as never, stubUsers() as never);
    const long = 'x'.repeat(4000);
    const history = Array.from({ length: 20 }, (_, i) => msg(`m${i}`, 'u1', `${long} ${i}`));
    await svc.generateReply({ userId: 'u1', conversationId: 'c1', history, prompt: 'hi', aiUserId: 'u-ai' });
    const req = gw.calls[0].req as { messages: Array<{ content: string }> };
    const totalChars = req.messages.reduce((s, m) => s + m.content.length, 0);
    // 2500-token budget ≈ 10k chars; the sent prompt must stay well
    // under it (system prompt + last turn kept, older turns dropped).
    expect(totalChars).toBeLessThan(11000);
  });
});
