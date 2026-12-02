import { ConversationsService } from './conversations.service';
import { ConversationType } from './dto';
import { InMemoryConversationRepository } from '../database/in-memory-repositories';
describe('ConversationsService', () => {
  it('creates DM/group and enforces membership', async () => {
    const s = new ConversationsService(new InMemoryConversationRepository());
    const g = await s.create('u1', ConversationType.GROUP, ['u2', 'u3'], 'Team');
    expect(g.participants).toHaveLength(3);
    expect(await s.isParticipant(g.id, 'u2')).toBe(true);
    expect(await s.isParticipant(g.id, 'u9')).toBe(false);
    expect(await s.listForUser('u3')).toHaveLength(1);
  });

  it('sets the disappearing timer (null = off) and validates the value', async () => {
    const s = new ConversationsService(new InMemoryConversationRepository());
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
    const s = new ConversationsService(new InMemoryConversationRepository());
    const a = await s.create('u1', ConversationType.GROUP, ['u2'], 'Timed');
    const b = await s.create('u1', ConversationType.GROUP, ['u2'], 'Untimed');
    await s.setDisappearing(a.id, 604800);
    expect(await s.listDisappearingTimers()).toEqual([{ conversationId: a.id, seconds: 604800 }]);
    await s.setDisappearing(a.id, null);
    expect(await s.listDisappearingTimers()).toEqual([]);
    expect(b.disappearingSeconds).toBeNull();
  });
});
