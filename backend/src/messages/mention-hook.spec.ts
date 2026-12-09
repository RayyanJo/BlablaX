/**
 * @AI mention hook spec (AI round, part 1): MessagesService fires
 * the mention handler fire-and-forget after the user's message is
 * saved — sending is never delayed or broken by the AI reply.
 */
import { MessagesService } from './messages.service';
import { MessageType } from './dto';
import { MentionRefusalError } from '../ai/mention.service';
import { InMemoryMessageRepository } from '../database/in-memory-repositories';
import { InMemoryOfflineQueueStore } from '../database/offline-queue-store';

const AI_ID = 'u-ai';

async function flush(times = 10): Promise<void> {
  for (let i = 0; i < times; i++) {
    await new Promise<void>((resolve) => setImmediate(resolve));
  }
}

function stubMention(impl?: Partial<{
  generateReply: (input: any) => Promise<{ content: string; model: string }>;
  getAiUserId: () => Promise<string | undefined>;
}>) {
  const calls: any[] = [];
  return {
    generateReplyCalls: calls,
    getAiUserId: impl?.getAiUserId ?? (async () => AI_ID),
    findAiUserId: async (): Promise<string | undefined> => AI_ID,
    generateReply:
      impl?.generateReply ??
      (async (input: any) => {
        calls.push(input);
        return { content: 'AI reply here.', model: 'qwen/qwen3.8-27b' };
      }),
  };
}

function setup(mention: any) {
  const repo = new InMemoryMessageRepository();
  const queue = new InMemoryOfflineQueueStore();
  const emitted: Array<{ conversationId: string; message: any }> = [];
  const realtime = {
    emitMessage: (conversationId: string, message: any) => {
      emitted.push({ conversationId, message });
    },
    emitMessageEdited: () => undefined,
    emitMessageDeleted: () => undefined,
    emitMessageReaction: () => undefined,
    isUserInConversationRoom: async () => false,
  };
  // ctor: repo, queue, convs?, metrics?, realtime?, notifications?,
  // users?, starred?, media?, mention?
  const s = new MessagesService(
    repo,
    queue,
    undefined,
    undefined,
    realtime as never,
    undefined,
    undefined,
    undefined,
    undefined,
    mention,
  );
  return { repo, queue, emitted, s };
}

describe('MessagesService @AI mention hook', () => {
  it('replies to @AI in a DM and flags the reply, quoting the trigger', async () => {
    const mention = stubMention();
    const { s, emitted } = setup(mention);
    const trigger = await s.send('c1', 'u1', MessageType.TEXT, '@AI ما الوقت؟', undefined, undefined, ['u1', 'u2']);
    await flush();
    const listed = await s.list('c1', 50, 'u1');
    expect(listed).toHaveLength(2);
    const reply = listed[1];
    expect(reply.senderId).toBe(AI_ID);
    expect(reply.content).toBe('AI reply here.');
    expect(reply.isAiReply).toBe(true);
    expect(reply.replyToId).toBe(trigger.id);
    expect(listed[0].isAiReply).toBe(false);
    // The reply went out live, like any other message.
    expect(emitted.map((e) => e.message.senderId)).toContain(AI_ID);
  });

  it('attaches retrieval citations to the delivered @AI reply (never in the reply text)', async () => {
    const mention = stubMention();
    const { s, emitted } = setup(mention);
    const seed = await s.send('c1', 'u1', MessageType.TEXT, 'قررنا نروح عالمطعم يوم الجمعة', undefined, undefined, ['u1', 'u2']);
    await s.send('c1', 'u1', MessageType.TEXT, '@AI متى نروح على المطعم؟', undefined, undefined, ['u1', 'u2']);
    await flush();
    const listed = await s.list('c1', 50, 'u1');
    expect(listed).toHaveLength(3);
    const reply = listed[2];
    expect(reply.senderId).toBe(AI_ID);
    expect(reply.content).toBe('AI reply here.');
    // Fix round 2, item 4: citations are persisted on the message row
    // (migration 012), so a RE-LISTED reply carries them too — the
    // old in-memory-only behaviour is gone (see the live copy below,
    // which is the same row).
    expect(reply.citations).toBeDefined();
    expect(reply.citations![0].messageId).toBe(seed.id);
    expect(reply.citations![0].content).toMatch(/المطعم/);
    // The reply text itself stays clean.
    expect(reply.content).not.toMatch(/المطعم/);
    // The live (realtime) copy is the delivered message object: it
    // carries citations as a JSON field, and the reply text itself
    // stays clean.
    const live = emitted.find((e) => e.message.senderId === AI_ID)!.message;
    expect(live.citations).toBeDefined();
    expect(live.citations[0].messageId).toBe(seed.id);
    expect(live.citations[0].content).toMatch(/المطعم/);
    expect(live.content).not.toMatch(/المطعم/);
    // The delivered reply names the model that actually served it.
    expect(live.model).toBe('qwen/qwen3.8-27b');
    // Survives JSON serialization to the app unchanged.
    expect(JSON.parse(JSON.stringify(live)).citations[0].messageId).toBe(seed.id);
  });

  it('replies in a group and does not reply to plain messages', async () => {
    const mention = stubMention();
    const { s } = setup(mention);
    await s.send('c1', 'u1', MessageType.TEXT, 'hello everyone', undefined, undefined, ['u1', 'u2', 'u3']);
    await flush();
    expect(await s.list('c1')).toHaveLength(1);
    await s.send('c1', 'u2', MessageType.TEXT, '@AI gpt-oss summarize this', undefined, undefined, ['u1', 'u2', 'u3']);
    await flush();
    expect(await s.list('c1')).toHaveLength(3);
  });

  it('never loops: the AI reply itself cannot trigger another reply', async () => {
    let calls = 0;
    const mention = stubMention({
      generateReply: async () => {
        calls += 1;
        return { content: '@AI again and again', model: 'qwen/qwen3.8-27b' };
      },
    });
    const { s } = setup(mention);
    // A message FROM the AI user that itself contains a mention.
    await s.send('c1', AI_ID, MessageType.TEXT, '@AI again and again', undefined, undefined, ['u1', AI_ID]);
    await flush();
    expect(calls).toBe(0);
    expect(await s.list('c1')).toHaveLength(1);
  });

  it('send() returns before the AI reply arrives (fire-and-forget)', async () => {
    let release!: (v: { content: string; model: string }) => void;
    const pending = new Promise<{ content: string; model: string }>((resolve) => {
      release = resolve;
    });
    const mention = stubMention({ generateReply: async () => pending });
    const { s } = setup(mention);
    const sent = await s.send('c1', 'u1', MessageType.TEXT, '@AI slow one', undefined, undefined, ['u1', 'u2']);
    expect(sent.content).toBe('@AI slow one');
    // The reply has not arrived yet — and send() did not wait for it.
    expect(await s.list('c1')).toHaveLength(1);
    release({ content: 'Finally, the answer.', model: 'qwen/qwen3.8-27b' });
    await flush();
    const listed = await s.list('c1');
    expect(listed).toHaveLength(2);
    expect(listed[1].content).toBe('Finally, the answer.');
  });

  it('a gateway failure never breaks sending: a short system note appears instead', async () => {
    const mention = stubMention({
      generateReply: async () => {
        throw new MentionRefusalError('AI is unavailable right now, please try again later.');
      },
    });
    const { s } = setup(mention);
    await s.send('c1', 'u1', MessageType.TEXT, '@AI hello', undefined, undefined, ['u1', 'u2']);
    await flush();
    const listed = await s.list('c1');
    expect(listed).toHaveLength(2);
    expect(listed[1].type).toBe(MessageType.SYSTEM);
    expect(listed[1].content).toBe('AI is unavailable right now, please try again later.');
    expect(listed[1].isAiReply).toBe(true);
  });

  it('a spent quota posts the honest quota note instead of a reply', async () => {
    const mention = stubMention({
      generateReply: async () => {
        throw new MentionRefusalError('Daily free AI limit reached (50/50 today). It resets at midnight UTC.');
      },
    });
    const { s } = setup(mention);
    await s.send('c1', 'u1', MessageType.TEXT, '@AI hello', undefined, undefined, ['u1', 'u2']);
    await flush();
    const listed = await s.list('c1');
    expect(listed).toHaveLength(2);
    expect(listed[1].type).toBe(MessageType.SYSTEM);
    expect(listed[1].content).toMatch(/Daily free AI limit/);
  });

  it('does nothing when no mention service is wired (old constructions)', async () => {
    const { s } = setup(undefined);
    await s.send('c1', 'u1', MessageType.TEXT, '@AI hello', undefined, undefined, ['u1', 'u2']);
    await flush();
    expect(await s.list('c1')).toHaveLength(1);
  });

  it('does nothing when the AI user cannot be resolved', async () => {
    const mention = stubMention({ getAiUserId: async () => undefined });
    mention.findAiUserId = async () => undefined;
    const { s } = setup(mention);
    await s.send('c1', 'u1', MessageType.TEXT, '@AI hello', undefined, undefined, ['u1', 'u2']);
    await flush();
    expect(await s.list('c1')).toHaveLength(1);
  });
});
