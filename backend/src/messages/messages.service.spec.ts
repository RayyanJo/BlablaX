import { MessagesService } from './messages.service';
import type { Message } from './messages.service';
import { MessageType, SendMessageDto } from './dto';
import { validate } from 'class-validator';
import { plainToInstance } from 'class-transformer';
import { InMemoryConversationRepository, InMemoryMessageRepository } from '../database/in-memory-repositories';
import { InMemoryOfflineQueueStore } from '../database/offline-queue-store';
import { ConversationsService } from '../conversations/conversations.service';
import { ConversationType } from '../conversations/dto';
describe('MessagesService', () => {
  it('sends, edits, reads, deletes and queues offline', async () => {
    const s = new MessagesService(new InMemoryMessageRepository(), new InMemoryOfflineQueueStore());
    const m = await s.send('c1', 'u1', MessageType.TEXT, 'hello');
    expect(await s.list('c1')).toHaveLength(1);
    expect((await s.edit(m.id, 'u1', 'hello!')).content).toBe('hello!');
    await expect(s.edit(m.id, 'u2', 'x')).rejects.toThrow();
    expect((await s.markRead(m.id, 'u2')).readBy).toContain('u2');
    await s.queueForOffline('u2', m);
    expect(await s.drainOfflineQueue('u2')).toHaveLength(1);
    expect(await s.drainOfflineQueue('u2')).toHaveLength(0); // drained once
    await s.delete(m.id, 'u1');
    expect(await s.list('c1')).toHaveLength(0); // soft-deleted
  });
});

/** Phase 1 batch A: reactions, quote-reply, silent delete, disappearing messages. */
describe('MessagesService (batch A)', () => {
  async function setup() {
    const convRepo = new InMemoryConversationRepository();
    const convs = new ConversationsService(convRepo, new InMemoryMessageRepository());
    const conv = await convs.create('u1', ConversationType.GROUP, ['u2'], 'Team');
    const repo = new InMemoryMessageRepository();
    const queue = new InMemoryOfflineQueueStore();
    const s = new MessagesService(repo, queue, convs);
    return { conv, convs, repo, queue, s };
  }

  it('toggles reactions on/off with counts and reactedByMe, enriched on list', async () => {
    const { conv, s } = await setup();
    const m = await s.send(conv.id, 'u1', MessageType.TEXT, 'hi');
    expect(m.reactions).toEqual([]);
    expect(m.replyTo).toBeNull();
    let r = await s.toggleReaction(m.id, conv.id, 'u1', '❤️');
    expect(r).toEqual([{ emoji: '❤️', count: 1, userIds: ['u1'], reactedByMe: true }]);
    r = await s.toggleReaction(m.id, conv.id, 'u2', '❤️');
    expect(r).toEqual([{ emoji: '❤️', count: 2, userIds: ['u1', 'u2'], reactedByMe: true }]);
    r = await s.toggleReaction(m.id, conv.id, 'u1', '❤️'); // toggle off
    expect(r).toEqual([{ emoji: '❤️', count: 1, userIds: ['u2'], reactedByMe: false }]);
    await s.toggleReaction(m.id, conv.id, 'u2', '👍');
    const listed = await s.list(conv.id, 50, 'u2');
    expect(listed[0].reactions).toEqual([
      { emoji: '❤️', count: 1, userIds: ['u2'], reactedByMe: true },
      { emoji: '👍', count: 1, userIds: ['u2'], reactedByMe: true },
    ]);
    await expect(s.toggleReaction('missing', conv.id, 'u1', '❤️')).rejects.toThrow('Message not found');
    await expect(s.toggleReaction(m.id, 'other-conv', 'u1', '❤️')).rejects.toThrow('Message not found');
  });

  it('resolves replyTo and nulls it when the original is deleted or missing', async () => {
    const { conv, s } = await setup();
    const orig = await s.send(conv.id, 'u1', MessageType.TEXT, 'original text');
    const reply = await s.send(conv.id, 'u2', MessageType.TEXT, 'quoting you', undefined, orig.id);
    expect(reply.replyToId).toBe(orig.id);
    expect(reply.replyTo).toEqual({ id: orig.id, senderId: 'u1', content: 'original text' });
    const orphan = await s.send(conv.id, 'u2', MessageType.TEXT, 'ghost quote', undefined, 'no-such-message');
    expect(orphan.replyTo).toBeNull();
    await s.delete(orig.id, 'u1');
    const listed = await s.list(conv.id, 50, 'u2');
    expect(listed.map((m) => m.id)).toEqual([reply.id, orphan.id]); // the deleted original is gone
    expect(listed.find((m) => m.id === reply.id)?.replyTo).toBeNull(); // quote of a deleted message: null, no tombstone
    expect(listed.find((m) => m.id === orphan.id)?.replyTo).toBeNull();
  });

  it('delete returns {deleted, messageId} only, and the message vanishes from list/search', async () => {
    const { conv, s } = await setup();
    const m = await s.send(conv.id, 'u1', MessageType.TEXT, 'secret hello');
    expect(await s.search('u2', 'secret')).toHaveLength(1);
    const res = await s.delete(m.id, 'u1');
    expect(res).toEqual({ deleted: true, messageId: m.id });
    expect(res).not.toHaveProperty('content'); // no row, no tombstone
    expect(await s.list(conv.id)).toHaveLength(0);
    expect(await s.search('u2', 'secret')).toHaveLength(0);
    await expect(s.delete(m.id, 'u2')).rejects.toThrow(); // only the sender can delete
  });

  it('a message deleted after queueing is never delivered from the offline queue', async () => {
    const { conv, queue, s } = await setup();
    const m = await s.send(conv.id, 'u1', MessageType.TEXT, 'for later');
    await s.queueForOffline('u2', m);
    await s.delete(m.id, 'u1');
    expect(await s.drainOfflineQueue('u2')).toHaveLength(0); // dropped on drain
    expect(await queue.size('u2')).toBe(0);
    // And a live queued message still drains normally.
    const m2 = await s.send(conv.id, 'u1', MessageType.TEXT, 'still here');
    await s.queueForOffline('u2', m2);
    const drained = await s.drainOfflineQueue('u2');
    expect(drained.map((x) => x.id)).toEqual([m2.id]);
  });

  it('disappearing messages: expired messages are hidden at read time and removed by the sweep', async () => {
    const { conv, convs, repo, s } = await setup();
    await convs.setDisappearing(conv.id, 86400);
    const old = await s.send(conv.id, 'u1', MessageType.TEXT, 'old');
    const fresh = await s.send(conv.id, 'u1', MessageType.TEXT, 'fresh');
    // Backdate the stored row (in-memory repo holds the same reference).
    const stored = await repo.findById(old.id);
    stored!.createdAt = new Date(Date.now() - 2 * 86400 * 1000);
    // Read-time defence: hidden from list even before the sweep runs.
    expect((await s.list(conv.id)).map((m) => m.id)).toEqual([fresh.id]);
    expect(await s.search('u1', 'old')).toHaveLength(0);
    expect(await s.search('u1', 'fresh')).toHaveLength(1);
    // The sweep soft-deletes it (same silent soft-delete as manual delete).
    expect(await s.deleteExpiredMessages()).toBe(1);
    expect((await repo.findById(old.id))?.deletedAt).toBeInstanceOf(Date);
    expect((await repo.findById(old.id))?.content).toBeUndefined();
    expect(await s.deleteExpiredMessages()).toBe(0); // nothing left to expire
    expect((await s.list(conv.id)).map((m) => m.id)).toEqual([fresh.id]);
  });

  it('emits live events through the realtime emitter when wired', async () => {
    const { conv, convs } = await setup();
    const emitter = { emitMessage: jest.fn(), emitMessageEdited: jest.fn(), emitMessageDeleted: jest.fn(), emitMessageReaction: jest.fn() };
    const repo = new InMemoryMessageRepository();
    const s = new MessagesService(repo, new InMemoryOfflineQueueStore(), convs, undefined, emitter as any);
    const m = await s.send(conv.id, 'u1', MessageType.TEXT, 'live');
    expect(emitter.emitMessage).toHaveBeenCalledWith(conv.id, expect.objectContaining({ id: m.id }));
    await s.edit(m.id, 'u1', 'live!');
    expect(emitter.emitMessageEdited).toHaveBeenCalledWith(conv.id, expect.objectContaining({ id: m.id, content: 'live!' }));
    await s.toggleReaction(m.id, conv.id, 'u2', '🔥');
    expect(emitter.emitMessageReaction).toHaveBeenCalledWith(conv.id, m.id, [{ emoji: '🔥', count: 1, userIds: ['u2'], reactedByMe: true }]);
    await s.delete(m.id, 'u1');
    expect(emitter.emitMessageDeleted).toHaveBeenCalledWith(conv.id, m.id);
  });
});

/** Push trigger: no notification for a recipient already viewing the conversation (2026-12-03). */
describe('MessagesService push trigger (open-conversation suppression)', () => {
  async function setup(roomCheck: (userId: string) => boolean | Promise<boolean>) {
    const convs = new ConversationsService(new InMemoryConversationRepository(), new InMemoryMessageRepository());
    const conv = await convs.create('u1', ConversationType.GROUP, ['u2', 'u3'], 'Team');
    const emitter = {
      emitMessage: jest.fn(), emitMessageEdited: jest.fn(), emitMessageDeleted: jest.fn(), emitMessageReaction: jest.fn(),
      isUserInConversationRoom: jest.fn(async (userId: string) => roomCheck(userId)),
    };
    const notifications = { notifyNewMessage: jest.fn(async () => ({ recipients: 0, sent: 0 })) };
    const s = new MessagesService(new InMemoryMessageRepository(), new InMemoryOfflineQueueStore(), convs, undefined, emitter as any, notifications as any);
    return { conv, s, emitter, notifications };
  }
  // notifyPush is fire-and-forget from send(): give it a turn to run.
  const flush = () => new Promise((resolve) => setTimeout(resolve, 10));

  it('skips the push for a recipient viewing the conversation, notifies the others', async () => {
    const { conv, s, notifications } = await setup((userId) => userId === 'u2');
    await s.send(conv.id, 'u1', MessageType.TEXT, 'hi', undefined, undefined, ['u1', 'u2', 'u3']);
    await flush();
    expect(notifications.notifyNewMessage).toHaveBeenCalledTimes(1);
    expect(notifications.notifyNewMessage).toHaveBeenCalledWith(expect.objectContaining({ recipients: ['u3'] }));
  });

  it('notifies everyone when nobody is viewing, and fails open when the room check throws', async () => {
    const { conv, s, notifications } = await setup(() => false);
    await s.send(conv.id, 'u1', MessageType.TEXT, 'hi', undefined, undefined, ['u1', 'u2', 'u3']);
    await flush();
    expect(notifications.notifyNewMessage).toHaveBeenCalledWith(expect.objectContaining({ recipients: ['u2', 'u3'] }));

    const failing = await setup(() => { throw new Error('adapter down'); });
    await failing.s.send(failing.conv.id, 'u1', MessageType.TEXT, 'hi', undefined, undefined, ['u1', 'u2', 'u3']);
    await flush();
    expect(failing.notifications.notifyNewMessage).toHaveBeenCalledWith(expect.objectContaining({ recipients: ['u2', 'u3'] }));
  });

  it('sends no push at all when every recipient is viewing the conversation', async () => {
    const { conv, s, notifications } = await setup(() => true);
    await s.send(conv.id, 'u1', MessageType.TEXT, 'hi', undefined, undefined, ['u1', 'u2', 'u3']);
    await flush();
    expect(notifications.notifyNewMessage).not.toHaveBeenCalled();
  });
});

/** Signature quick-reaction: message type 'dolphin' (2026-12-03). */
describe('MessagesService (dolphin)', () => {
  async function setup() {
    const convRepo = new InMemoryConversationRepository();
    const convs = new ConversationsService(convRepo, new InMemoryMessageRepository());
    const group = await convs.create('u1', ConversationType.GROUP, ['u2'], 'Team');
    const dm = await convs.create('u1', ConversationType.DM, ['u2']);
    const repo = new InMemoryMessageRepository();
    const queue = new InMemoryOfflineQueueStore();
    const s = new MessagesService(repo, queue, convs);
    return { group, dm, convs, repo, queue, s };
  }

  it('sends a dolphin with empty content and no mediaId, in a group and in a DM', async () => {
    const { group, dm, s } = await setup();
    const inGroup = await s.send(group.id, 'u1', MessageType.DOLPHIN);
    expect(inGroup.type).toBe(MessageType.DOLPHIN);
    expect(inGroup.type).toBe('dolphin');
    expect(inGroup.content).toBeUndefined();
    expect(inGroup.mediaId).toBeUndefined();
    const inDm = await s.send(dm.id, 'u2', MessageType.DOLPHIN, '');
    expect(inDm.type).toBe('dolphin');
    expect(inDm.content).toBe('');
    // Persisted and returned by history/list exactly like a text message.
    expect((await s.list(group.id)).map((m) => m.id)).toEqual([inGroup.id]);
    expect((await s.list(dm.id)).map((m) => m.id)).toEqual([inDm.id]);
  });

  it('SendMessageDto validation accepts dolphin and still rejects unknown types', async () => {
    const ok = await validate(plainToInstance(SendMessageDto, { type: 'dolphin' }));
    expect(ok).toHaveLength(0);
    const okText = await validate(plainToInstance(SendMessageDto, { type: 'text', content: 'hi' }));
    expect(okText).toHaveLength(0);
    const bad = await validate(plainToInstance(SendMessageDto, { type: 'unicorn' }));
    expect(bad.length).toBeGreaterThan(0);
  });

  it('a dolphin has no searchable text: search never matches it and never crashes', async () => {
    const { group, s } = await setup();
    await s.send(group.id, 'u1', MessageType.DOLPHIN);
    await s.send(group.id, 'u1', MessageType.TEXT, 'hello dolphin fan');
    expect(await s.search('u1', 'dolphin')).toHaveLength(1); // only the text message
    expect((await s.search('u1', 'dolphin'))[0].type).toBe(MessageType.TEXT);
    expect(await s.search('u1', 'hello')).toHaveLength(1);
  });

  it('reactions, quote-reply, silent delete and disappearing expiry all work on a dolphin', async () => {
    const { group, convs, repo, s } = await setup();
    const d = await s.send(group.id, 'u1', MessageType.DOLPHIN);
    const r = await s.toggleReaction(d.id, group.id, 'u2', '🐬');
    expect(r).toEqual([{ emoji: '🐬', count: 1, userIds: ['u2'], reactedByMe: true }]);
    const reply = await s.send(group.id, 'u2', MessageType.TEXT, 'nice dolphin', undefined, d.id);
    expect(reply.replyTo).toEqual({ id: d.id, senderId: 'u1', content: '' });
    const res = await s.delete(d.id, 'u1');
    expect(res).toEqual({ deleted: true, messageId: d.id });
    expect((await s.list(group.id)).map((m) => m.id)).toEqual([reply.id]);

    // Disappearing-message expiry hides a dolphin at read time like any message.
    await convs.setDisappearing(group.id, 86400);
    const old = await s.send(group.id, 'u1', MessageType.DOLPHIN);
    const stored = await repo.findById(old.id);
    stored!.createdAt = new Date(Date.now() - 2 * 86400 * 1000);
    expect((await s.list(group.id)).map((m) => m.id)).toEqual([reply.id]);
    expect(await s.deleteExpiredMessages()).toBe(1);
  });

  it('emits a dolphin live via the realtime emitter exactly like a text message', async () => {
    const { group, convs } = await setup();
    const emitter = { emitMessage: jest.fn(), emitMessageEdited: jest.fn(), emitMessageDeleted: jest.fn(), emitMessageReaction: jest.fn() };
    const s = new MessagesService(new InMemoryMessageRepository(), new InMemoryOfflineQueueStore(), convs, undefined, emitter as any);
    const m = await s.send(group.id, 'u1', MessageType.DOLPHIN);
    expect(emitter.emitMessage).toHaveBeenCalledWith(group.id, expect.objectContaining({ id: m.id, type: 'dolphin' }));
  });
});

/** Fix #5: message-history pagination — initial page is the LATEST N, `before` walks older pages. */
describe('MessagesService (message-history pagination — fix #5)', () => {
  async function setup() {
    const convRepo = new InMemoryConversationRepository();
    const convs = new ConversationsService(convRepo, new InMemoryMessageRepository());
    const conv = await convs.create('u1', ConversationType.GROUP, ['u2'], 'Team');
    const repo = new InMemoryMessageRepository();
    const s = new MessagesService(repo, new InMemoryOfflineQueueStore(), convs);
    return { conv, convs, repo, s };
  }

  /** Send n messages and return the full history in the service's own order. */
  async function seed(s: MessagesService, repo: InMemoryMessageRepository, convId: string, n: number) {
    const sent: Message[] = [];
    for (let i = 1; i <= n; i++) sent.push(await s.send(convId, 'u1', MessageType.TEXT, `msg ${i}`));
    // Pin distinct createdAt values (1s apart, insertion order):
    // in-memory create() stamps new Date(), so rapid sends can share a
    // millisecond and the (createdAt, id) tiebreak would reorder them.
    const base = Date.now() - n * 1000;
    for (let i = 0; i < sent.length; i++) {
      const stored = await repo.findById(sent[i].id);
      stored!.createdAt = new Date(base + i * 1000);
    }
    const all = await s.list(convId, 100, 'u1');
    expect(all).toHaveLength(n);
    expect(all.map((m) => m.id)).toEqual(sent.map((m) => m.id)); // chronological, insertion order
    return { sent, all };
  }

  it('initial page returns the NEWEST messages once history passes the page size', async () => {
    const { conv, repo, s } = await setup();
    const { all } = await seed(s, repo, conv.id, 55);
    const page = await s.list(conv.id, 50, 'u1');
    expect(page).toHaveLength(50);
    // Newest 50, chronological within the page — the first 5 are NOT here.
    expect(page.map((m) => m.id)).toEqual(all.slice(5).map((m) => m.id));
    expect(page[0].content).toBe('msg 6');
    expect(page[49].content).toBe('msg 55');
  });

  it('before walks the whole history backwards with no gaps or duplicates', async () => {
    const { conv, repo, s } = await setup();
    const { all } = await seed(s, repo, conv.id, 55);
    const page1 = await s.list(conv.id, 50, 'u1');
    const page2 = await s.list(conv.id, 50, 'u1', page1[0].id);
    expect(page2.map((m) => m.id)).toEqual(all.slice(0, 5).map((m) => m.id));
    expect(page2[0].content).toBe('msg 1');
    // Both pages together cover all 55 exactly once, in order.
    expect([...page2, ...page1].map((m) => m.id)).toEqual(all.map((m) => m.id));
    // Paging past the oldest message is an empty page, not an error.
    expect(await s.list(conv.id, 50, 'u1', page2[0].id)).toEqual([]);
  });

  it('before with an unknown id, or an id from another conversation, fails closed with 404', async () => {
    const { conv, convs, repo, s } = await setup();
    await seed(s, repo, conv.id, 3);
    await expect(s.list(conv.id, 50, 'u1', 'no-such-message')).rejects.toThrow('Message not found');
    const other = await convs.create('u1', ConversationType.GROUP, ['u2'], 'Other');
    const foreign = await s.send(other.id, 'u1', MessageType.TEXT, 'elsewhere');
    await expect(s.list(conv.id, 50, 'u1', foreign.id)).rejects.toThrow('Message not found');
  });

  it('a silently-deleted message is skipped by paging and never breaks the walk', async () => {
    const { conv, repo, s } = await setup();
    const { sent } = await seed(s, repo, conv.id, 55);
    await s.delete(sent[29].id, 'u1'); // 'msg 30', mid-history
    const survivors = (await s.list(conv.id, 100, 'u1')).map((m) => m.id);
    expect(survivors).toHaveLength(54);
    expect(survivors).not.toContain(sent[29].id);
    const page1 = await s.list(conv.id, 50, 'u1');
    const page2 = await s.list(conv.id, 50, 'u1', page1[0].id);
    expect([...page2, ...page1].map((m) => m.id)).toEqual(survivors);
  });

  it('limit clamps to 1–100', async () => {
    const { conv, repo, s } = await setup();
    await seed(s, repo, conv.id, 3);
    expect(await s.list(conv.id, 500, 'u1')).toHaveLength(3); // clamped to 100, only 3 exist
    expect(await s.list(conv.id, 0, 'u1')).toHaveLength(1); // clamped to 1
  });
});
