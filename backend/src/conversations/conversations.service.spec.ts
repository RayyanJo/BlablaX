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
});
