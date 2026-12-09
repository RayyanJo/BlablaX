/**
 * Security round, part A — conversation membership & participants.
 *
 * Written FIRST (failing) against the pre-fix service, then the service /
 * repositories / controller were fixed until this file passes. Uses the
 * in-memory repositories only (no DB, no network).
 */
import { BadRequestException, ForbiddenException, NotFoundException } from '@nestjs/common';
import { ConversationsService } from './conversations.service';
import { ConversationType } from './dto';
import { InMemoryConversationRepository, InMemoryMessageRepository, InMemoryUserRepository } from '../database/in-memory-repositories';
import { UsersService } from '../users/users.service';

describe('ConversationsService security (membership & participants)', () => {
  async function setup() {
    const users = new InMemoryUserRepository();
    const usersService = new UsersService(users);
    const owner = await usersService.create({ email: 'sec-owner@x.test', displayName: 'Owner', passwordHash: 'h' });
    const admin = await usersService.create({ email: 'sec-admin@x.test', displayName: 'Admin', passwordHash: 'h' });
    const member = await usersService.create({ email: 'sec-member@x.test', displayName: 'Member', passwordHash: 'h' });
    const outsider = await usersService.create({ email: 'sec-out@x.test', displayName: 'Outsider', passwordHash: 'h' });
    const stranger = await usersService.create({ email: 'sec-stranger@x.test', displayName: 'Stranger', passwordHash: 'h' });
    const convRepo = new InMemoryConversationRepository();
    const s = new ConversationsService(convRepo, new InMemoryMessageRepository(), users);
    const group = await s.create(owner.id, ConversationType.GROUP, [admin.id, member.id], 'Team');
    // Promote admin + pin deterministic joinedAt values by mutating the
    // stored conversation directly (the repo under test owns the rows).
    const stored = await convRepo.get(group.id);
    const joined = (id: string) => stored?.participants.find((p) => p.userId === id);
    if (joined(admin.id)) joined(admin.id)!.role = 'admin';
    if (joined(owner.id)) joined(owner.id)!.joinedAt = new Date('2026-12-09T06:00:00.000Z');
    if (joined(member.id)) joined(member.id)!.joinedAt = new Date('2026-12-09T06:01:00.000Z');
    if (joined(admin.id)) joined(admin.id)!.joinedAt = new Date('2026-12-09T06:02:00.000Z');
    return { s, convRepo, usersService, owner, admin, member, outsider, stranger, group };
  }

  /** Fresh group where the owner is the ONLY participant. */
  async function soloSetup() {
    const { s, owner, outsider } = await setup();
    const solo = await s.create(owner.id, ConversationType.GROUP, [], 'Solo');
    return { s, owner, outsider, solo };
  }

  describe('get(id, viewerId?)', () => {
    it('returns the conversation to a participant viewer', async () => {
      const { s, group, member } = await setup();
      const got = await s.get(group.id, member.id);
      expect(got.id).toBe(group.id);
    });

    it('returns the conversation with no viewer (existing behaviour)', async () => {
      const { s, group } = await setup();
      expect((await s.get(group.id)).id).toBe(group.id);
    });

    it('403s a non-participant viewer', async () => {
      const { s, group, outsider } = await setup();
      await expect(s.get(group.id, outsider.id)).rejects.toThrow(ForbiddenException);
    });

    it('404s a missing conversation id (valid UUID)', async () => {
      const { s, member } = await setup();
      await expect(s.get('019a1f2e-0000-7000-8000-000000000099', member.id)).rejects.toThrow(NotFoundException);
    });

    it('404s (never 500s) a non-UUID id', async () => {
      const { s, member } = await setup();
      await expect(s.get('not-a-uuid', member.id)).rejects.toThrow(NotFoundException);
      await expect(s.get('123', member.id)).rejects.toThrow(NotFoundException);
    });
  });

  describe('setAvatar / setArchived with a non-UUID id', () => {
    it('404s (never 500s) — both used to call repo.get directly', async () => {
      const { s, owner } = await setup();
      await expect(s.setAvatar('not-a-uuid', owner.id, 'some-media')).rejects.toThrow(NotFoundException);
      await expect(s.setArchived('not-a-uuid', owner.id, true)).rejects.toThrow(NotFoundException);
    });
  });

  describe('create() block check', () => {
    it('403s when the creator blocked (or is blocked by) a participant', async () => {
      const { s, owner, outsider, usersService } = await setup();
      await s.create(owner.id, ConversationType.GROUP, [outsider.id], 'Ok');
      // Outsider blocks the owner afterwards: a NEW conversation must fail.
      await usersService.block(outsider.id, owner.id);
      await expect(s.create(owner.id, ConversationType.GROUP, [outsider.id], 'Nope')).rejects.toThrow(ForbiddenException);
    });

    it('skips the block check when no users repo is wired (old constructions)', async () => {
      const s = new ConversationsService(new InMemoryConversationRepository(), new InMemoryMessageRepository());
      const g = await s.create('u1', ConversationType.GROUP, ['u2'], 'Team');
      expect(g.participants).toHaveLength(2);
    });
  });

  describe('getOrCreateDm() block check', () => {
    it('403s when either party blocked the other (no DM created)', async () => {
      const { s, owner, outsider, usersService } = await setup();
      await usersService.block(owner.id, outsider.id);
      await expect(s.getOrCreateDm(owner.id, outsider.id)).rejects.toThrow(ForbiddenException);
      await expect(s.getOrCreateDm(outsider.id, owner.id)).rejects.toThrow(ForbiddenException);
      expect(await s.listForUser(owner.id)).toHaveLength(1); // only the group
    });

    it('403s even when a DM already exists between the blocked pair', async () => {
      const { s, owner, outsider, usersService } = await setup();
      const first = await s.getOrCreateDm(owner.id, outsider.id);
      expect(first.created).toBe(true);
      await usersService.block(outsider.id, owner.id);
      await expect(s.getOrCreateDm(owner.id, outsider.id)).rejects.toThrow(ForbiddenException);
    });
  });

  describe('addParticipant(callerId, id, userId, role)', () => {
    it('404s a missing conversation', async () => {
      const { s, owner, outsider } = await setup();
      await expect(s.addParticipant(owner.id, '019a1f2e-0000-7000-8000-000000000099', outsider.id, 'member')).rejects.toThrow(NotFoundException);
    });

    it('403s a caller who is not a participant', async () => {
      const { s, group, outsider, stranger } = await setup();
      await expect(s.addParticipant(outsider.id, group.id, stranger.id, 'member')).rejects.toThrow(ForbiddenException);
    });

    it('403s a member caller (only owner/admin may add)', async () => {
      const { s, group, member, stranger } = await setup();
      await expect(s.addParticipant(member.id, group.id, stranger.id, 'member')).rejects.toThrow(ForbiddenException);
    });

    it('lets an admin add a member but not an admin', async () => {
      const { s, group, admin, stranger } = await setup();
      const updated = await s.addParticipant(admin.id, group.id, stranger.id, 'member');
      expect(updated.participants.some((p) => p.userId === stranger.id && p.role === 'member')).toBe(true);
      const other = await setup();
      await expect(other.s.addParticipant(other.admin.id, other.group.id, other.stranger.id, 'admin')).rejects.toThrow(ForbiddenException);
    });

    it('lets the owner add an admin', async () => {
      const { s, group, owner, stranger } = await setup();
      const updated = await s.addParticipant(owner.id, group.id, stranger.id, 'admin');
      expect(updated.participants.some((p) => p.userId === stranger.id && p.role === 'admin')).toBe(true);
    });

    it('400s an invalid role', async () => {
      const { s, group, owner, stranger } = await setup();
      await expect(s.addParticipant(owner.id, group.id, stranger.id, 'superuser' as any)).rejects.toThrow(BadRequestException);
      await expect(s.addParticipant(owner.id, group.id, stranger.id, 'owner' as any)).rejects.toThrow(BadRequestException);
    });

    it('404s when the target user does not exist (users repo wired)', async () => {
      const { s, group, owner } = await setup();
      await expect(s.addParticipant(owner.id, group.id, '019a1f2e-0000-7000-8000-000000000077', 'member')).rejects.toThrow(NotFoundException);
    });

    it('403s when the target blocked (or is blocked by) the caller', async () => {
      const { s, group, owner, stranger, usersService } = await setup();
      await usersService.block(stranger.id, owner.id);
      await expect(s.addParticipant(owner.id, group.id, stranger.id, 'member')).rejects.toThrow(ForbiddenException);
    });

    it('403s when the target blocked (or is blocked by) any current participant', async () => {
      const { s, group, owner, member, stranger, usersService } = await setup();
      await usersService.block(stranger.id, member.id);
      await expect(s.addParticipant(owner.id, group.id, stranger.id, 'member')).rejects.toThrow(ForbiddenException);
    });

    it('keeps the legacy 3-arg internal form working (communities service)', async () => {
      const { s, group, stranger } = await setup();
      const updated = await (s as any).addParticipant(group.id, stranger.id, 'member');
      expect(updated.participants.some((p) => p.userId === stranger.id)).toBe(true);
    });
  });

  describe('leaveConversation(id, userId)', () => {
    it('404s a missing conversation and 403s a non-participant', async () => {
      const { s, group, outsider } = await setup();
      await expect(s.leaveConversation('019a1f2e-0000-7000-8000-000000000099', outsider.id)).rejects.toThrow(NotFoundException);
      await expect(s.leaveConversation(group.id, outsider.id)).rejects.toThrow(ForbiddenException);
    });

    it('removes a member; the owner stays owner', async () => {
      const { s, group, member, owner } = await setup();
      const updated = await s.leaveConversation(group.id, member.id);
      expect(updated.participants.some((p) => p.userId === member.id)).toBe(false);
      expect(updated.participants.find((p) => p.userId === owner.id)?.role).toBe('owner');
    });

    it('transfers ownership to the admin (even a later-joined one) when the owner leaves', async () => {
      const { s, group, owner, admin } = await setup();
      const updated = await s.leaveConversation(group.id, owner.id);
      expect(updated.participants.some((p) => p.userId === owner.id)).toBe(false);
      expect(updated.participants.find((p) => p.userId === admin.id)?.role).toBe('owner');
    });

    it('transfers ownership to the earliest-joined remaining member when no admin remains', async () => {
      const { s, group, owner, member, admin } = await setup();
      await s.leaveConversation(group.id, admin.id);
      const updated = await s.leaveConversation(group.id, owner.id);
      expect(updated.participants.find((p) => p.userId === member.id)?.role).toBe('owner');
    });

    it('just removes the last participant when the owner leaves alone', async () => {
      const { s, solo, owner } = await soloSetup();
      const updated = await s.leaveConversation(solo.id, owner.id);
      expect(updated.participants).toHaveLength(0);
    });
  });

  describe('removeParticipant(callerId, id, userId)', () => {
    it('404s a missing conversation and 403s a non-participant caller', async () => {
      const { s, group, owner, outsider } = await setup();
      await expect(s.removeParticipant(owner.id, '019a1f2e-0000-7000-8000-000000000099', outsider.id)).rejects.toThrow(NotFoundException);
      await expect(s.removeParticipant(outsider.id, group.id, owner.id)).rejects.toThrow(ForbiddenException);
    });

    it('403s a non-owner caller (admin included)', async () => {
      const { s, group, admin, member } = await setup();
      await expect(s.removeParticipant(admin.id, group.id, member.id)).rejects.toThrow(ForbiddenException);
      await expect(s.removeParticipant(member.id, group.id, admin.id)).rejects.toThrow(ForbiddenException);
    });

    it('403s removing the owner (the owner must leave to transfer ownership)', async () => {
      const { s, group, owner } = await setup();
      await expect(s.removeParticipant(owner.id, group.id, owner.id)).rejects.toThrow(ForbiddenException);
    });

    it('404s when the target is not a participant', async () => {
      const { s, group, owner, stranger } = await setup();
      await expect(s.removeParticipant(owner.id, group.id, stranger.id)).rejects.toThrow(NotFoundException);
    });

    it('removes the target', async () => {
      const { s, group, owner, member } = await setup();
      const updated = await s.removeParticipant(owner.id, group.id, member.id);
      expect(updated.participants.some((p) => p.userId === member.id)).toBe(false);
      expect(updated.participants).toHaveLength(2);
    });
  });

  describe('setParticipantRole(callerId, id, userId, role)', () => {
    it('404s a missing conversation and 403s a non-participant caller', async () => {
      const { s, group, owner, member, outsider } = await setup();
      await expect(s.setParticipantRole(owner.id, '019a1f2e-0000-7000-8000-000000000099', member.id, 'admin')).rejects.toThrow(NotFoundException);
      await expect(s.setParticipantRole(outsider.id, group.id, member.id, 'admin')).rejects.toThrow(ForbiddenException);
    });

    it('403s a non-owner caller (admin included)', async () => {
      const { s, group, admin, member } = await setup();
      await expect(s.setParticipantRole(admin.id, group.id, member.id, 'admin')).rejects.toThrow(ForbiddenException);
    });

    it('404s when the target is not a participant', async () => {
      const { s, group, owner, stranger } = await setup();
      await expect(s.setParticipantRole(owner.id, group.id, stranger.id, 'admin')).rejects.toThrow(NotFoundException);
    });

    it('403s changing the owner’s own role', async () => {
      const { s, group, owner } = await setup();
      await expect(s.setParticipantRole(owner.id, group.id, owner.id, 'member')).rejects.toThrow(ForbiddenException);
    });

    it('400s an invalid role', async () => {
      const { s, group, owner, member } = await setup();
      await expect(s.setParticipantRole(owner.id, group.id, member.id, 'owner' as any)).rejects.toThrow(BadRequestException);
      await expect(s.setParticipantRole(owner.id, group.id, member.id, 'superuser' as any)).rejects.toThrow(BadRequestException);
    });

    it('promotes and demotes', async () => {
      const { s, group, owner, member } = await setup();
      const promoted = await s.setParticipantRole(owner.id, group.id, member.id, 'admin');
      expect(promoted.participants.find((p) => p.userId === member.id)?.role).toBe('admin');
      const demoted = await s.setParticipantRole(owner.id, group.id, member.id, 'member');
      expect(demoted.participants.find((p) => p.userId === member.id)?.role).toBe('member');
    });
  });

  describe('repository: removeParticipant / setParticipantRole', () => {
    it('removes and re-roles through the in-memory repo', async () => {
      const { convRepo, group, member, admin } = await setup();
      const afterRemove = await convRepo.removeParticipant(group.id, member.id);
      expect(afterRemove?.participants.some((p) => p.userId === member.id)).toBe(false);
      const afterRole = await convRepo.setParticipantRole(group.id, admin.id, 'member');
      expect(afterRole?.participants.find((p) => p.userId === admin.id)?.role).toBe('member');
      expect(await convRepo.removeParticipant('019a1f2e-0000-7000-8000-000000000099', member.id)).toBeUndefined();
      expect(await convRepo.setParticipantRole('019a1f2e-0000-7000-8000-000000000099', member.id, 'admin')).toBeUndefined();
    });
  });
});
