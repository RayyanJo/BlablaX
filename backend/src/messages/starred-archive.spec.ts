import { MessagesService } from './messages.service';
import { MessagesController } from './messages.controller';
import { MessageType } from './dto';
import { InMemoryConversationRepository, InMemoryMessageRepository, InMemoryStarredMessageRepository, InMemoryUserRepository } from '../database/in-memory-repositories';
import { InMemoryOfflineQueueStore } from '../database/offline-queue-store';
import { ConversationsService } from '../conversations/conversations.service';
import { ConversationType } from '../conversations/dto';

/** Starred messages + per-user archive (2026-12-03). */
describe('Starred messages + archive', () => {
  async function setup() {
    const users = new InMemoryUserRepository();
    const u1 = await users.create({ email: 'u1@blablax.local', displayName: 'User One' });
    const u2 = await users.create({ email: 'u2@blablax.local', displayName: 'User Two' });
    const convRepo = new InMemoryConversationRepository();
    const msgRepo = new InMemoryMessageRepository();
    const starredRepo = new InMemoryStarredMessageRepository(msgRepo);
    const convs = new ConversationsService(convRepo, msgRepo);
    const conv = await convs.create(u1.id, ConversationType.GROUP, [u2.id], 'Team');
    const s = new MessagesService(msgRepo, new InMemoryOfflineQueueStore(), convs, undefined, undefined, undefined, users, starredRepo);
    const controller = new MessagesController(s, convs);
    return { users, u1, u2, convRepo, msgRepo, starredRepo, convs, conv, s, controller };
  }

  it('toggles a star on/off and enriches starredByMe on list/send', async () => {
    const { conv, s, u1, u2 } = await setup();
    const m = await s.send(conv.id, u1.id, MessageType.TEXT, 'keep this');
    expect(m.starredByMe).toBe(false); // a fresh message is never starred
    expect(await s.toggleStar(m.id, conv.id, u2.id)).toEqual({ starred: true, messageId: m.id });
    const listed = await s.list(conv.id, 50, u2.id);
    expect(listed[0].starredByMe).toBe(true);
    expect((await s.list(conv.id, 50, u1.id))[0].starredByMe).toBe(false); // per-user, not shared
    expect(await s.toggleStar(m.id, conv.id, u2.id)).toEqual({ starred: false, messageId: m.id });
    expect((await s.list(conv.id, 50, u2.id))[0].starredByMe).toBe(false);
  });

  it('toggleStar 404s for a missing message or a message in another conversation', async () => {
    const { conv, convs, s, u1 } = await setup();
    const m = await s.send(conv.id, u1.id, MessageType.TEXT, 'hi');
    await expect(s.toggleStar('missing', conv.id, u1.id)).rejects.toThrow('Message not found');
    const other = await convs.create(u1.id, ConversationType.GROUP, [], 'Other');
    await expect(s.toggleStar(m.id, other.id, u1.id)).rejects.toThrow('Message not found');
  });

  it('star via the controller: 403 for a non-participant, success for a participant', async () => {
    const { conv, controller, s, u1, u2 } = await setup();
    const m = await s.send(conv.id, u1.id, MessageType.TEXT, 'hi');
    await expect(controller.star(conv.id, m.id, 'u9')).rejects.toThrow('Not a participant');
    await expect(controller.star(conv.id, m.id, u2.id)).resolves.toEqual({ starred: true, messageId: m.id });
  });

  it('listStarred is newest-starred-first, paginates, and filters by q (incl. Arabic normalisation)', async () => {
    const { conv, s, u1, u2 } = await setup();
    const m1 = await s.send(conv.id, u1.id, MessageType.TEXT, 'أحمد قال مرحبا');
    const m2 = await s.send(conv.id, u2.id, MessageType.TEXT, 'shopping list: milk');
    const m3 = await s.send(conv.id, u1.id, MessageType.TEXT, 'meeting at noon');
    await s.toggleStar(m1.id, conv.id, u2.id);
    await s.toggleStar(m2.id, conv.id, u2.id);
    await s.toggleStar(m3.id, conv.id, u2.id);
    const all = await s.listStarred(u2.id);
    expect(all.total).toBe(3);
    expect(all.items.map((i) => i.id)).toEqual([m3.id, m2.id, m1.id]); // newest starred first
    expect(all.items[0]).toEqual(expect.objectContaining({
      id: m3.id, conversationId: conv.id, conversationTitle: 'Team',
      senderId: u1.id, senderDisplayName: 'User One', type: MessageType.TEXT,
      content: 'meeting at noon', starredAt: expect.any(Date),
    }));
    const page1 = await s.listStarred(u2.id, { limit: 2, offset: 0 });
    expect(page1.items.map((i) => i.id)).toEqual([m3.id, m2.id]);
    expect(page1.total).toBe(3);
    const page2 = await s.listStarred(u2.id, { limit: 2, offset: 2 });
    expect(page2.items.map((i) => i.id)).toEqual([m1.id]);
    // q: plain substring…
    expect((await s.listStarred(u2.id, { q: 'milk' })).items.map((i) => i.id)).toEqual([m2.id]);
    // …and Arabic-normalised: 'احمد' (bare alef) finds 'أحمد' (hamza alef).
    expect((await s.listStarred(u2.id, { q: 'احمد' })).items.map((i) => i.id)).toEqual([m1.id]);
    expect((await s.listStarred(u2.id, { q: 'no match anywhere' })).total).toBe(0);
    // Stars are per-user: u1 starred nothing.
    expect((await s.listStarred(u1.id)).total).toBe(0);
  });

  it('deleting a message removes its stars (silently — it never resurfaces in the starred list)', async () => {
    const { conv, s, starredRepo, u1, u2 } = await setup();
    const m = await s.send(conv.id, u1.id, MessageType.TEXT, 'secret');
    await s.toggleStar(m.id, conv.id, u2.id);
    expect(await starredRepo.isStarred(u2.id, m.id)).toBe(true);
    const res = await s.delete(m.id, u1.id);
    expect(res).toEqual({ deleted: true, messageId: m.id });
    expect(res).not.toHaveProperty('content'); // no row, no tombstone
    expect(await starredRepo.isStarred(u2.id, m.id)).toBe(false);
    expect((await s.listStarred(u2.id)).total).toBe(0);
  });

  it('archive toggle hides the conversation from listForUser and shows it in listArchived (with lastMessage)', async () => {
    const { conv, convs, msgRepo, s, u1, u2 } = await setup();
    const m = await msgRepo.create({ conversationId: conv.id, senderId: u1.id, type: MessageType.TEXT, content: 'hello' });
    m.createdAt = new Date('2026-12-03T10:00:00.000Z');
    expect(await convs.setArchived(conv.id, u1.id, true)).toEqual({ conversationId: conv.id, archived: true });
    expect(await convs.listForUser(u1.id)).toHaveLength(0); // archived: hidden for u1…
    expect(await convs.listForUser(u2.id)).toHaveLength(1); // …but NOT for u2 (per-user archive)
    const archived = await convs.listArchived(u1.id);
    expect(archived).toHaveLength(1);
    expect(archived[0].id).toBe(conv.id);
    expect(archived[0].lastMessage?.id).toBe(m.id);
    expect(archived[0].updatedAt).toEqual(m.createdAt);
    expect(await convs.listArchived(u2.id)).toHaveLength(0);
    // Unarchive brings it back.
    expect(await convs.setArchived(conv.id, u1.id, false)).toEqual({ conversationId: conv.id, archived: false });
    expect(await convs.listForUser(u1.id)).toHaveLength(1);
    expect(await convs.listArchived(u1.id)).toHaveLength(0);
  });

  it('setArchived 404s for a missing conversation and 403s for a non-participant', async () => {
    const { conv, convs, u1 } = await setup();
    await expect(convs.setArchived('missing', u1.id, true)).rejects.toThrow('Conversation not found');
    await expect(convs.setArchived(conv.id, 'u9', true)).rejects.toThrow('Not a participant');
  });

  it('a new message auto-unarchives for recipients, but the sender stays archived', async () => {
    const { conv, convs, s, u1, u2 } = await setup();
    // u1 archives; u2 sends → u1 is unarchived by the new message.
    await convs.setArchived(conv.id, u1.id, true);
    expect(await convs.listForUser(u1.id)).toHaveLength(0);
    await s.send(conv.id, u2.id, MessageType.TEXT, 'ping', undefined, undefined, [u1.id, u2.id]);
    expect(await convs.listForUser(u1.id)).toHaveLength(1);
    expect(await convs.listArchived(u1.id)).toHaveLength(0);
    // The sender stays archived: u2 archives, then u2 sends → still archived for u2.
    await convs.setArchived(conv.id, u2.id, true);
    await s.send(conv.id, u2.id, MessageType.TEXT, 'another', undefined, undefined, [u1.id, u2.id]);
    expect(await convs.listForUser(u2.id)).toHaveLength(0);
    expect(await convs.listArchived(u2.id)).toHaveLength(1);
    // …while u1 (a recipient) is unaffected by u2's archive.
    expect(await convs.listForUser(u1.id)).toHaveLength(1);
  });
});
