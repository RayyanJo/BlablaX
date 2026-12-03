import { ConversationsService } from './conversations.service';
import { ConversationType } from './dto';
import { InMemoryConversationRepository, InMemoryMessageRepository } from '../database/in-memory-repositories';
import { MessageType } from '../messages/dto';
describe('ConversationsService', () => {
  it('creates DM/group and enforces membership', async () => {
    const s = new ConversationsService(new InMemoryConversationRepository(), new InMemoryMessageRepository());
    const g = await s.create('u1', ConversationType.GROUP, ['u2', 'u3'], 'Team');
    expect(g.participants).toHaveLength(3);
    expect(await s.isParticipant(g.id, 'u2')).toBe(true);
    expect(await s.isParticipant(g.id, 'u9')).toBe(false);
    expect(await s.listForUser('u3')).toHaveLength(1);
  });

  it('sets the disappearing timer (null = off) and validates the value', async () => {
    const s = new ConversationsService(new InMemoryConversationRepository(), new InMemoryMessageRepository());
    const g = await s.create('u1', ConversationType.GROUP, ['u2'], 'Team');
    expect(g.disappearingSeconds).toBeNull();
    expect((await s.setDisappearing(g.id, 86400)).disappearingSeconds).toBe(86400);
    expect((await s.setDisappearing(g.id, 604800)).disappearingSeconds).toBe(604800);
    expect((await s.setDisappearing(g.id, 7776000)).disappearingSeconds).toBe(7776000);
    expect((await s.setDisappearing(g.id, null)).disappearingSeconds).toBeNull();
    await expect(s.setDisappearing(g.id, 123)).rejects.toThrow('seconds must be null, 86400, 604800 or 7776000');
    await expect(s.setDisappearing(g.id, 0)).rejects.toThrow('seconds must be null');
    await expect(s.setDisappearing('missing', 86400)).rejects.toThrow('Conversation not found');
  });

  it('lists only conversations with a timer switched on', async () => {
    const s = new ConversationsService(new InMemoryConversationRepository(), new InMemoryMessageRepository());
    const a = await s.create('u1', ConversationType.GROUP, ['u2'], 'Timed');
    const b = await s.create('u1', ConversationType.GROUP, ['u2'], 'Untimed');
    await s.setDisappearing(a.id, 604800);
    expect(await s.listDisappearingTimers()).toEqual([{ conversationId: a.id, seconds: 604800 }]);
    await s.setDisappearing(a.id, null);
    expect(await s.listDisappearingTimers()).toEqual([]);
    expect(b.disappearingSeconds).toBeNull();
  });

  it('attaches the latest message per conversation, null when empty', async () => {
    const msgRepo = new InMemoryMessageRepository();
    const s = new ConversationsService(new InMemoryConversationRepository(), msgRepo);
    const team = await s.create('u1', ConversationType.GROUP, ['u2'], 'Team');
    const empty = await s.create('u1', ConversationType.GROUP, ['u2'], 'Empty');
    const m1 = await msgRepo.create({ conversationId: team.id, senderId: 'u1', type: MessageType.TEXT, content: 'first' });
    const m2 = await msgRepo.create({ conversationId: team.id, senderId: 'u2', type: MessageType.TEXT, content: 'second' });
    // Explicit times so the test does not depend on same-millisecond creation.
    m1.createdAt = new Date('2026-12-03T10:00:00.000Z');
    m2.createdAt = new Date('2026-12-03T10:05:00.000Z');
    const list = await s.listForUser('u2');
    const teamRow = list.find((c) => c.id === team.id);
    expect(teamRow?.lastMessage?.id).toBe(m2.id);
    expect(teamRow?.lastMessage?.content).toBe('second');
    expect(teamRow?.lastMessage?.conversationId).toBe(team.id);
    expect(teamRow?.updatedAt).toEqual(m2.createdAt);
    const emptyRow = list.find((c) => c.id === empty.id);
    expect(emptyRow?.lastMessage).toBeNull();
    expect(emptyRow?.updatedAt).toEqual(emptyRow?.createdAt);
  });

  it('skips a soft-deleted latest message and shows the previous one', async () => {
    const msgRepo = new InMemoryMessageRepository();
    const s = new ConversationsService(new InMemoryConversationRepository(), msgRepo);
    const team = await s.create('u1', ConversationType.GROUP, ['u2'], 'Team');
    const m1 = await msgRepo.create({ conversationId: team.id, senderId: 'u1', type: MessageType.TEXT, content: 'kept' });
    const m2 = await msgRepo.create({ conversationId: team.id, senderId: 'u2', type: MessageType.TEXT, content: 'deleted later' });
    m1.createdAt = new Date('2026-12-03T10:00:00.000Z');
    m2.createdAt = new Date('2026-12-03T10:05:00.000Z');
    await msgRepo.softDelete(m2.id);
    const [row] = await s.listForUser('u2');
    expect(row.lastMessage?.id).toBe(m1.id);
    expect(row.lastMessage?.content).toBe('kept');
    expect(row.updatedAt).toEqual(m1.createdAt);
    // All messages deleted: no preview at all (silent delete shows nothing).
    await msgRepo.softDelete(m1.id);
    const [rowAfter] = await s.listForUser('u2');
    expect(rowAfter.lastMessage).toBeNull();
  });
});
