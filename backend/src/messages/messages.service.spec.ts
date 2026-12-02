import { MessagesService } from './messages.service';
import { MessageType } from './dto';
import { InMemoryMessageRepository } from '../database/in-memory-repositories';
import { InMemoryOfflineQueueStore } from '../database/offline-queue-store';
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
