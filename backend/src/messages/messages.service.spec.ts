import { MessagesService } from './messages.service';
import { MessageType } from './dto';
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
