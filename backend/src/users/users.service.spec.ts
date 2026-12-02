import { UsersService } from './users.service';
import { InMemoryUserRepository } from '../database/in-memory-repositories';
describe('UsersService', () => {
  it('creates, blocks and reports', async () => {
    const s = new UsersService(new InMemoryUserRepository());
    const a = await s.create({ email: 'a@x.test', displayName: 'A', passwordHash: 'h' });
    const b = await s.create({ email: 'b@x.test', displayName: 'B', passwordHash: 'h' });
    expect((await s.findByEmail('a@x.test'))?.id).toBe(a.id);
    await s.block(a.id, b.id, 'spam');
    expect(await s.isBlocked(a.id, b.id)).toBe(true);
    expect((await s.report(a.id, b.id, 'spam')).status).toBe('open');
    expect((await s.updatePrivacy(a.id, { allowAiInGroups: true })).allowAiInGroups).toBe(true);
  });
});
