/**
 * Fix round 2 — conversations service: mute (item 2), true delete
 * (item 3), unread counts + mark-read (item 7), citations round-trip
 * (item 4, repository level).
 *
 * In-memory repositories only (no DB, no network).
 */
import { ForbiddenException, NotFoundException } from '@nestjs/common';
import { ConversationsService } from './conversations.service';
import { ConversationType } from './dto';
import { MessagesService } from '../messages/messages.service';
import { MessageType } from '../messages/dto';
import { InMemoryConversationRepository, InMemoryMessageRepository, InMemoryUserRepository } from '../database/in-memory-repositories';
import { InMemoryOfflineQueueStore } from '../database/offline-queue-store';
import { UsersService } from '../users/users.service';

const MISSING = '00000000-0000-0000-0000-000000000000';

async function setup() {
  const usersRepo = new InMemoryUserRepository();
  const users = new UsersService(usersRepo);
  const u1 = await users.create({ email: 'r2-u1@x.test', displayName: 'U1', passwordHash: 'h' });
  const u2 = await users.create({ email: 'r2-u2@x.test', displayName: 'U2', passwordHash: 'h' });
  const u3 = await users.create({ email: 'r2-u3@x.test', displayName: 'U3', passwordHash: 'h' });
  const convRepo = new InMemoryConversationRepository();
  const msgRepo = new InMemoryMessageRepository();
  const convs = new ConversationsService(convRepo, msgRepo, usersRepo);
  const msgs = new MessagesService(msgRepo, new InMemoryOfflineQueueStore(), convs);
  return { convs, msgs, msgRepo, u1, u2, u3 };
}

async function sendAt(msgs: MessagesService, msgRepo: InMemoryMessageRepository, convId: string, senderId: string, content: string, at: string, participants: string[]) {
  const m = await msgs.send(convId, senderId, MessageType.TEXT, content, undefined, undefined, participants);
  (await msgRepo.findById(m.id))!.createdAt = new Date(at);
  return m;
}

describe('ConversationsService mute (fix round 2, item 2)', () => {
  it('mutes / unmutes for the caller only; list + get carry the flag', async () => {
    const { convs, u1, u2 } = await setup();
    const g = await convs.create(u1.id, ConversationType.GROUP, [u2.id], 'Team');
    expect((await convs.listForUser(u2.id))[0].muted).toBe(false);
    expect(await convs.setMuted(g.id, u2.id, true)).toEqual({ conversationId: g.id, muted: true });
    expect((await convs.listForUser(u2.id))[0].muted).toBe(true);
    // The owner's view is untouched.
    expect((await convs.listForUser(u1.id))[0].muted).toBe(false);
    expect((await convs.get(g.id, u2.id)).muted).toBe(true);
    expect(await convs.setMuted(g.id, u2.id, false)).toEqual({ conversationId: g.id, muted: false });
    expect((await convs.listForUser(u2.id))[0].muted).toBe(false);
  });

  it('403 for a non-member, 404 for unknown / malformed ids', async () => {
    const { convs, u1, u2, u3 } = await setup();
    const g = await convs.create(u1.id, ConversationType.GROUP, [u2.id], 'Team');
    await expect(convs.setMuted(g.id, u3.id, true)).rejects.toThrow(ForbiddenException);
    await expect(convs.setMuted(MISSING, u1.id, true)).rejects.toThrow(NotFoundException);
    await expect(convs.setMuted('not-a-uuid', u1.id, true)).rejects.toThrow(NotFoundException);
  });
});

describe('ConversationsService true delete (fix round 2, item 3)', () => {
  it('a DM is deleted for BOTH users by either participant', async () => {
    const { convs, u1, u2 } = await setup();
    const dm = await convs.create(u1.id, ConversationType.DM, [u2.id]);
    expect(await convs.deleteConversation(dm.id, u2.id)).toEqual({ deleted: true, conversationId: dm.id });
    expect(await convs.listForUser(u1.id)).toHaveLength(0);
    expect(await convs.listForUser(u2.id)).toHaveLength(0);
    await expect(convs.get(dm.id, u1.id)).rejects.toThrow(NotFoundException);
    // A fresh DM between the same pair can be created again (empty).
    const again = await convs.create(u1.id, ConversationType.DM, [u2.id]);
    expect(again.id).not.toBe(dm.id);
  });

  it('a group is deleted only by its owner; members get 403 (use leave)', async () => {
    const { convs, u1, u2, u3 } = await setup();
    const g = await convs.create(u1.id, ConversationType.GROUP, [u2.id], 'Team');
    await expect(convs.deleteConversation(g.id, u2.id)).rejects.toThrow(ForbiddenException);
    expect(await convs.deleteConversation(g.id, u1.id)).toEqual({ deleted: true, conversationId: g.id });
    expect(await convs.listForUser(u1.id)).toHaveLength(0);
    expect(await convs.listForUser(u2.id)).toHaveLength(0);
    await expect(convs.get(g.id, u2.id)).rejects.toThrow(NotFoundException);
  });

  it('404 unknown, 403 non-participant', async () => {
    const { convs, u1, u2, u3 } = await setup();
    const g = await convs.create(u1.id, ConversationType.GROUP, [u2.id], 'Team');
    await expect(convs.deleteConversation(MISSING, u1.id)).rejects.toThrow(NotFoundException);
    await expect(convs.deleteConversation('not-a-uuid', u1.id)).rejects.toThrow(NotFoundException);
    await expect(convs.deleteConversation(g.id, u3.id)).rejects.toThrow(ForbiddenException);
  });
});

describe('ConversationsService unread counts (fix round 2, item 7)', () => {
  it('counts others’ messages after the watermark; own messages never count', async () => {
    const { convs, msgs, msgRepo, u1, u2 } = await setup();
    const dm = await convs.create(u1.id, ConversationType.DM, [u2.id]);
    expect((await convs.listForUser(u2.id))[0].unreadCount).toBe(0);
    await sendAt(msgs, msgRepo, dm.id, u1.id, 'one', '2026-12-09T10:00:00.000Z', [u1.id, u2.id]);
    await sendAt(msgs, msgRepo, dm.id, u1.id, 'two', '2026-12-09T10:01:00.000Z', [u1.id, u2.id]);
    // u2 has 2 unread; u1 (the sender) has 0.
    expect((await convs.listForUser(u2.id))[0].unreadCount).toBe(2);
    expect((await convs.listForUser(u1.id))[0].unreadCount).toBe(0);
    expect((await convs.get(dm.id, u2.id)).unreadCount).toBe(2);
    // A message FROM u2 does not add to u2's own unread count.
    await sendAt(msgs, msgRepo, dm.id, u2.id, 'reply', '2026-12-09T10:02:00.000Z', [u1.id, u2.id]);
    expect((await convs.listForUser(u2.id))[0].unreadCount).toBe(2);
    expect((await convs.listForUser(u1.id))[0].unreadCount).toBe(1);
  });

  it('fetching the message list marks the conversation read; a new message re-opens the count', async () => {
    const { convs, msgs, msgRepo, u1, u2 } = await setup();
    const dm = await convs.create(u1.id, ConversationType.DM, [u2.id]);
    await sendAt(msgs, msgRepo, dm.id, u1.id, 'one', '2026-12-09T10:00:00.000Z', [u1.id, u2.id]);
    await sendAt(msgs, msgRepo, dm.id, u1.id, 'two', '2026-12-09T10:01:00.000Z', [u1.id, u2.id]);
    await msgs.list(dm.id, 50, u2.id);
    expect((await convs.listForUser(u2.id))[0].unreadCount).toBe(0);
    await sendAt(msgs, msgRepo, dm.id, u1.id, 'three', '2026-12-09T10:02:00.000Z', [u1.id, u2.id]);
    expect((await convs.listForUser(u2.id))[0].unreadCount).toBe(1);
    expect(await convs.markRead(dm.id, u2.id)).toEqual({ conversationId: dm.id, unreadCount: 0 });
    expect((await convs.listForUser(u2.id))[0].unreadCount).toBe(0);
  });

  it('a stale (paged-back) fetch never regresses the watermark', async () => {
    const { convs, msgs, msgRepo, u1, u2 } = await setup();
    const dm = await convs.create(u1.id, ConversationType.DM, [u2.id]);
    const m1 = await sendAt(msgs, msgRepo, dm.id, u1.id, 'one', '2026-12-09T10:00:00.000Z', [u1.id, u2.id]);
    await sendAt(msgs, msgRepo, dm.id, u1.id, 'two', '2026-12-09T10:01:00.000Z', [u1.id, u2.id]);
    await msgs.list(dm.id, 50, u2.id); // watermark -> 10:01, unread 0
    const m3 = await sendAt(msgs, msgRepo, dm.id, u1.id, 'three', '2026-12-09T10:02:00.000Z', [u1.id, u2.id]);
    expect((await convs.listForUser(u2.id))[0].unreadCount).toBe(1);
    // Page back to before m3: the page's newest message is 10:01.
    await msgs.list(dm.id, 50, u2.id, m3.id);
    expect((await convs.listForUser(u2.id))[0].unreadCount).toBe(1);
    void m1;
  });

  it('a silently-deleted message stops counting as unread', async () => {
    const { convs, msgs, msgRepo, u1, u2 } = await setup();
    const dm = await convs.create(u1.id, ConversationType.DM, [u2.id]);
    const m = await sendAt(msgs, msgRepo, dm.id, u1.id, 'vanish', '2026-12-09T10:00:00.000Z', [u1.id, u2.id]);
    expect((await convs.listForUser(u2.id))[0].unreadCount).toBe(1);
    await msgs.delete(m.id, u1.id);
    expect((await convs.listForUser(u2.id))[0].unreadCount).toBe(0);
  });

  it('markRead 404s unknown and 403s a non-member', async () => {
    const { convs, u1, u2, u3 } = await setup();
    const dm = await convs.create(u1.id, ConversationType.DM, [u2.id]);
    await expect(convs.markRead(MISSING, u1.id)).rejects.toThrow(NotFoundException);
    await expect(convs.markRead(dm.id, u3.id)).rejects.toThrow(ForbiddenException);
  });

  it('archived conversations carry unreadCount too', async () => {
    const { convs, msgs, msgRepo, u1, u2 } = await setup();
    const dm = await convs.create(u1.id, ConversationType.DM, [u2.id]);
    await sendAt(msgs, msgRepo, dm.id, u1.id, 'hi', '2026-12-09T10:00:00.000Z', [u1.id, u2.id]);
    await convs.setArchived(dm.id, u2.id, true);
    const archived = await convs.listArchived(u2.id);
    expect(archived).toHaveLength(1);
    expect(archived[0].unreadCount).toBe(1);
  });
});

describe('MessageRepository citations round-trip (fix round 2, item 4)', () => {
  it('stores citations on create and returns them on find/list', async () => {
    const msgRepo = new InMemoryMessageRepository();
    const citations = [{ messageId: 'm-src', content: 'source snippet' }];
    const m = await msgRepo.create({ conversationId: 'c1', senderId: 'u-ai', type: MessageType.TEXT, content: 'answer', citations });
    expect((await msgRepo.findById(m.id))?.citations).toEqual(citations);
    expect((await msgRepo.list('c1', 50))[0].citations).toEqual(citations);
    // A plain message has no citations field at all.
    const plain = await msgRepo.create({ conversationId: 'c1', senderId: 'u1', type: MessageType.TEXT, content: 'hi' });
    expect((await msgRepo.findById(plain.id))?.citations).toBeUndefined();
  });
});
