import { ConversationsService } from './conversations.service';
import { ConversationType, CreateDmDto } from './dto';
import { BadRequestException, NotFoundException } from '@nestjs/common';
import { validate } from 'class-validator';
import { plainToInstance } from 'class-transformer';
import { InMemoryConversationRepository, InMemoryMessageRepository, InMemoryUserRepository } from '../database/in-memory-repositories';
import { UsersService } from '../users/users.service';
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

  describe('getOrCreateDm (QR add-friend, idempotent)', () => {
    async function setup() {
      const users = new InMemoryUserRepository();
      const usersService = new UsersService(users);
      const a = await usersService.create({ email: 'dm-a@x.test', displayName: 'A', passwordHash: 'h' });
      const b = await usersService.create({ email: 'dm-b@x.test', displayName: 'B', passwordHash: 'h' });
      const c = await usersService.create({ email: 'dm-c@x.test', displayName: 'C', passwordHash: 'h' });
      const s = new ConversationsService(new InMemoryConversationRepository(), new InMemoryMessageRepository(), users);
      return { s, a, b, c };
    }

    it('creates on first call and returns the same DM on the second call', async () => {
      const { s, a, b } = await setup();
      const first = await s.getOrCreateDm(a.id, b.id);
      expect(first.created).toBe(true);
      expect(first.conversation.type).toBe(ConversationType.DM);
      expect(first.conversation.participants.map((p) => p.userId).sort()).toEqual([a.id, b.id].sort());
      const second = await s.getOrCreateDm(a.id, b.id);
      expect(second.created).toBe(false);
      expect(second.conversation.id).toBe(first.conversation.id);
      // And from the other side: the same DM, not a second one.
      const fromB = await s.getOrCreateDm(b.id, a.id);
      expect(fromB.created).toBe(false);
      expect(fromB.conversation.id).toBe(first.conversation.id);
      expect(await s.listForUser(a.id)).toHaveLength(1);
    });

    it('rejects a self-DM with 400', async () => {
      const { s, a } = await setup();
      await expect(s.getOrCreateDm(a.id, a.id)).rejects.toThrow(BadRequestException);
      await expect(s.getOrCreateDm(a.id, '')).rejects.toThrow(BadRequestException);
    });

    it('throws 404 when either user does not exist', async () => {
      const { s, a } = await setup();
      await expect(s.getOrCreateDm(a.id, 'no-such-user')).rejects.toThrow(NotFoundException);
      await expect(s.getOrCreateDm('no-such-user', a.id)).rejects.toThrow(NotFoundException);
    });

    it('is not confused with a group containing the same two users', async () => {
      const { s, a, b, c } = await setup();
      const group = await s.create(a.id, ConversationType.GROUP, [b.id, c.id], 'Trio');
      expect(group.participants).toHaveLength(3);
      // A group with a + b (plus c) must not satisfy the DM lookup.
      const dm = await s.getOrCreateDm(a.id, b.id);
      expect(dm.created).toBe(true);
      expect(dm.conversation.type).toBe(ConversationType.DM);
      expect(dm.conversation.id).not.toBe(group.id);
      expect(dm.conversation.participants).toHaveLength(2);
      // A two-person group must not satisfy it either.
      const pair = await s.create(a.id, ConversationType.GROUP, [c.id], 'Pair');
      expect(pair.participants).toHaveLength(2);
      const dm2 = await s.getOrCreateDm(a.id, c.id);
      expect(dm2.created).toBe(true);
      expect(dm2.conversation.id).not.toBe(pair.id);
    });
  });

  describe('CreateDmDto validation', () => {
    it('accepts a UUID userId and rejects anything else', async () => {
      expect(await validate(plainToInstance(CreateDmDto, { userId: '019a1f2e-0000-7000-8000-000000000005' }))).toHaveLength(0);
      expect((await validate(plainToInstance(CreateDmDto, { userId: 'not-a-uuid' }))).length).toBeGreaterThan(0);
      expect((await validate(plainToInstance(CreateDmDto, {}))).length).toBeGreaterThan(0);
    });
  });
});
