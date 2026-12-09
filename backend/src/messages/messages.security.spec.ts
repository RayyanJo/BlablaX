import { ForbiddenException } from '@nestjs/common';
import { MessagesService } from './messages.service';
import { MessageType } from './dto';
import { InMemoryConversationRepository, InMemoryMessageRepository, InMemoryUserRepository } from '../database/in-memory-repositories';
import { InMemoryOfflineQueueStore } from '../database/offline-queue-store';
import { ConversationsService } from '../conversations/conversations.service';
import { ConversationType } from '../conversations/dto';

/**
 * Security round, part C — block enforcement on send (2026-12-09).
 *
 * MessagesService.send() used to never consult the block list:
 * isBlocked() existed on the user repository but was never called on
 * the send path, so a blocked user could keep messaging the blocker
 * (DM) or a group containing them. The fix checks, before repo.create,
 * every other participant in participantIds: if isBlocked(senderId,
 * other) the send fails closed with 403 and nothing is persisted.
 *
 * Fail-closed scope decision (documented): a group send is refused
 * outright when the sender is blocked with ANY participant — one
 * member can therefore silence another in every shared group. The
 * softer alternative (per-recipient delivery filtering) is left to a
 * later round; this round does NOT implement delivery filtering.
 *
 * Skip rules (back-compat with older manual constructions): when no
 * user repository is wired (this.users undefined) or participantIds
 * is empty/undefined, the check is skipped and send behaves as before.
 */
describe('MessagesService send — block enforcement (security round C)', () => {
  async function setup(withUsers = true) {
    const users = new InMemoryUserRepository();
    const u1 = await users.create({ email: 'u1@blablax.local', displayName: 'U1' });
    const u2 = await users.create({ email: 'u2@blablax.local', displayName: 'U2' });
    const u3 = await users.create({ email: 'u3@blablax.local', displayName: 'U3' });
    const convs = new ConversationsService(new InMemoryConversationRepository(), new InMemoryMessageRepository());
    const dm = await convs.create(u1.id, ConversationType.DM, [u2.id]);
    const group = await convs.create(u1.id, ConversationType.GROUP, [u2.id, u3.id], 'Team');
    const repo = new InMemoryMessageRepository();
    const queue = new InMemoryOfflineQueueStore();
    // Constructor order: repo, queue, convs, metrics?, realtime?,
    // notifications?, users?, starred?, media? — users is 7th.
    const s = withUsers
      ? new MessagesService(repo, queue, convs, undefined, undefined, undefined, users)
      : new MessagesService(repo, queue, convs);
    return { users, u1, u2, u3, convs, dm, group, repo, queue, s };
  }

  it('DM: sender blocked by the other participant → 403 and nothing is saved', async () => {
    const { users, u1, u2, dm, repo, s } = await setup();
    await users.block(u2.id, u1.id); // u2 blocked u1
    await expect(
      s.send(dm.id, u1.id, MessageType.TEXT, 'hi', undefined, undefined, [u1.id, u2.id]),
    ).rejects.toThrow(ForbiddenException);
    expect(await repo.list(dm.id)).toHaveLength(0);
    expect(await s.list(dm.id)).toHaveLength(0);
  });

  it('DM: sender blocked the other participant → 403 and nothing is saved (other direction)', async () => {
    const { users, u1, u2, dm, repo, s } = await setup();
    await users.block(u1.id, u2.id); // u1 blocked u2
    await expect(
      s.send(dm.id, u1.id, MessageType.TEXT, 'hi', undefined, undefined, [u1.id, u2.id]),
    ).rejects.toThrow(ForbiddenException);
    expect(await repo.list(dm.id)).toHaveLength(0);
  });

  it('DM: blocked recipient cannot message the blocker either → 403', async () => {
    const { users, u1, u2, dm, repo, s } = await setup();
    await users.block(u1.id, u2.id); // u1 blocked u2
    await expect(
      s.send(dm.id, u2.id, MessageType.TEXT, 'hi back', undefined, undefined, [u2.id, u1.id]),
    ).rejects.toThrow(ForbiddenException);
    expect(await repo.list(dm.id)).toHaveLength(0);
  });

  it('group: sender blocked with ANY participant → 403, whole send refused (fail-closed)', async () => {
    const { users, u1, u2, u3, group, repo, s } = await setup();
    await users.block(u3.id, u1.id); // u3 blocked u1; u2 is fine
    await expect(
      s.send(group.id, u1.id, MessageType.TEXT, 'hi all', undefined, undefined, [u1.id, u2.id, u3.id]),
    ).rejects.toThrow(ForbiddenException);
    expect(await repo.list(group.id)).toHaveLength(0);
  });

  it('no block → send succeeds exactly as before (DM and group)', async () => {
    const { u1, u2, u3, dm, group, s } = await setup();
    const inDm = await s.send(dm.id, u1.id, MessageType.TEXT, 'hi', undefined, undefined, [u1.id, u2.id]);
    expect(inDm.content).toBe('hi');
    const inGroup = await s.send(group.id, u1.id, MessageType.TEXT, 'hi all', undefined, undefined, [u1.id, u2.id, u3.id]);
    expect(inGroup.content).toBe('hi all');
    expect(await s.list(dm.id)).toHaveLength(1);
    expect(await s.list(group.id)).toHaveLength(1);
  });

  it('no user repository wired (older manual constructions) → check skipped, send succeeds', async () => {
    const { u1, u2, dm, s } = await setup(false);
    const m = await s.send(dm.id, u1.id, MessageType.TEXT, 'hi', undefined, undefined, [u1.id, u2.id]);
    expect(m.content).toBe('hi');
    expect(await s.list(dm.id)).toHaveLength(1);
  });

  it('participantIds empty/undefined → check skipped, send succeeds', async () => {
    const { u1, dm, s } = await setup();
    const m1 = await s.send(dm.id, u1.id, MessageType.TEXT, 'no participants arg');
    expect(m1.content).toBe('no participants arg');
    const m2 = await s.send(dm.id, u1.id, MessageType.TEXT, 'empty participants', undefined, undefined, []);
    expect(m2.content).toBe('empty participants');
    expect(await s.list(dm.id)).toHaveLength(2);
  });
});
