/**
 * Fix round 2, item 1 — unblock (GET /users/blocked +
 * DELETE /users/block/:userId), service level.
 */
import { NotFoundException } from '@nestjs/common';
import { UsersService } from './users.service';
import { InMemoryUserRepository } from '../database/in-memory-repositories';

describe('UsersService unblock (fix round 2)', () => {
  async function setup() {
    const s = new UsersService(new InMemoryUserRepository());
    const a = await s.create({ email: 'a@x.test', displayName: 'A', passwordHash: 'h' });
    const b = await s.create({ email: 'b@x.test', displayName: 'B', passwordHash: 'h' });
    const c = await s.create({ email: 'c@x.test', displayName: 'C', passwordHash: 'h' });
    return { s, a, b, c };
  }

  it('lists blocked users (newest first) with public views only, then unblocks', async () => {
    const { s, a, b, c } = await setup();
    expect(await s.listBlocked(a.id)).toEqual([]);
    await s.block(a.id, b.id, 'spam');
    await s.block(a.id, c.id);
    const listed = await s.listBlocked(a.id);
    expect(listed).toHaveLength(2);
    // Both blocked users, in newest-first order (same-millisecond
    // ties keep insertion order, so only the set is asserted here).
    expect(listed.map((r) => r.id).sort()).toEqual([b.id, c.id].sort());
    const byId = new Map(listed.map((r) => [r.id, r]));
    expect(byId.get(b.id)?.reason).toBe('spam');
    expect(byId.get(c.id)?.reason).toBeUndefined();
    // Public view only: never email, plan or role.
    for (const row of listed) {
      expect(row.displayName).toBeDefined();
      expect((row as Record<string, unknown>).email).toBeUndefined();
      expect((row as Record<string, unknown>).plan).toBeUndefined();
      expect((row as Record<string, unknown>).role).toBeUndefined();
      expect(row.blockedAt).toBeInstanceOf(Date);
    }
    // The other direction is untouched: b blocked nobody.
    expect(await s.listBlocked(b.id)).toEqual([]);
    expect(await s.isBlocked(a.id, b.id)).toBe(true);

    const res = await s.unblock(a.id, b.id);
    expect(res).toEqual({ unblocked: true });
    expect(await s.isBlocked(a.id, b.id)).toBe(false);
    expect((await s.listBlocked(a.id)).map((r) => r.id)).toEqual([c.id]);
  });

  it('unblock is idempotent: a second unblock reports false, never throws', async () => {
    const { s, a, b } = await setup();
    await s.block(a.id, b.id);
    expect(await s.unblock(a.id, b.id)).toEqual({ unblocked: true });
    expect(await s.unblock(a.id, b.id)).toEqual({ unblocked: false });
    expect(await s.unblock(a.id, b.id)).toEqual({ unblocked: false });
  });

  it('unblock 404s for an unknown user', async () => {
    const { s, a, b } = await setup();
    await s.block(a.id, b.id);
    await expect(s.unblock(a.id, '00000000-0000-0000-0000-000000000000')).rejects.toThrow(NotFoundException);
    await expect(s.unblock('00000000-0000-0000-0000-000000000000', b.id)).rejects.toThrow(NotFoundException);
  });

  it('listBlocked 404s for an unknown caller', async () => {
    const { s } = await setup();
    await expect(s.listBlocked('00000000-0000-0000-0000-000000000000')).rejects.toThrow(NotFoundException);
  });
});
