import { NotFoundException } from '@nestjs/common';
import { validate } from 'class-validator';
import { plainToInstance } from 'class-transformer';
import { UsersService } from './users.service';
import { InMemoryUserRepository } from '../database/in-memory-repositories';
import { UpdateProfileDto } from './dto';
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

  describe('updateProfile', () => {
    it('persists displayName + bio + avatarUrl and returns the updated record', async () => {
      const s = new UsersService(new InMemoryUserRepository());
      const u = await s.create({ email: 'p@x.test', displayName: 'Old', passwordHash: 'h' });
      const updated = await s.updateProfile(u.id, { displayName: 'New Name', bio: 'Hello world', avatarUrl: 'https://cdn.example/x.png' });
      expect(updated.displayName).toBe('New Name');
      expect(updated.bio).toBe('Hello world');
      expect(updated.avatarUrl).toBe('https://cdn.example/x.png');
      // Persisted, not just returned: a fresh read sees the new values.
      const reread = await s.findById(u.id);
      expect(reread?.displayName).toBe('New Name');
      expect(reread?.bio).toBe('Hello world');
      expect(reread?.avatarUrl).toBe('https://cdn.example/x.png');
    });

    it('leaves untouched fields alone on a partial update', async () => {
      const s = new UsersService(new InMemoryUserRepository());
      const u = await s.create({ email: 'p2@x.test', displayName: 'Keep', passwordHash: 'h' });
      const updated = await s.updateProfile(u.id, { bio: 'only bio' });
      expect(updated.displayName).toBe('Keep');
      expect(updated.bio).toBe('only bio');
    });

    it('throws NotFoundException for an unknown user', async () => {
      const s = new UsersService(new InMemoryUserRepository());
      await expect(s.updateProfile('no-such-user', { displayName: 'X' })).rejects.toThrow(NotFoundException);
    });
  });

  describe('getPublicProfile (QR-safe public view)', () => {
    it('returns only id, displayName, bio, avatarUrl — never email or private fields', async () => {
      const s = new UsersService(new InMemoryUserRepository());
      const u = await s.create({ email: 'pub@x.test', displayName: 'Pub', passwordHash: 'h' });
      await s.updateProfile(u.id, { bio: 'Hello', avatarUrl: 'https://cdn.example/a.png' });
      const view = await s.getPublicProfile(u.id);
      expect(view).toEqual({ id: u.id, displayName: 'Pub', bio: 'Hello', avatarUrl: 'https://cdn.example/a.png' });
      expect(view).not.toHaveProperty('email');
      expect(view).not.toHaveProperty('passwordHash');
      expect(view).not.toHaveProperty('role');
      expect(view).not.toHaveProperty('plan');
    });

    it('omits bio / avatarUrl entirely when the record has none', async () => {
      const s = new UsersService(new InMemoryUserRepository());
      const u = await s.create({ email: 'bare@x.test', displayName: 'Bare', passwordHash: 'h' });
      const view = await s.getPublicProfile(u.id);
      expect(view).toEqual({ id: u.id, displayName: 'Bare' });
      expect('bio' in view).toBe(false);
      expect('avatarUrl' in view).toBe(false);
    });

    it('has the same shape for self and for another user', async () => {
      const s = new UsersService(new InMemoryUserRepository());
      const a = await s.create({ email: 'self@x.test', displayName: 'Self', passwordHash: 'h' });
      const b = await s.create({ email: 'other@x.test', displayName: 'Other', passwordHash: 'h' });
      const selfView = await s.getPublicProfile(a.id);
      const otherView = await s.getPublicProfile(b.id);
      expect(Object.keys(selfView).sort()).toEqual(Object.keys(otherView).sort());
      expect(selfView).not.toHaveProperty('email');
      expect(otherView).not.toHaveProperty('email');
    });

    it('throws NotFoundException for an unknown id', async () => {
      const s = new UsersService(new InMemoryUserRepository());
      await expect(s.getPublicProfile('no-such-user')).rejects.toThrow(NotFoundException);
    });
  });

  describe('UpdateProfileDto validation', () => {
    it('accepts a valid profile payload', async () => {
      const errors = await validate(plainToInstance(UpdateProfileDto, { displayName: 'A', bio: 'b', avatarUrl: 'https://cdn.example/x.png' }));
      expect(errors).toHaveLength(0);
    });

    it('accepts displayName of exactly 100 chars and bio of exactly 500 chars', async () => {
      const errors = await validate(plainToInstance(UpdateProfileDto, { displayName: 'x'.repeat(100), bio: 'y'.repeat(500) }));
      expect(errors).toHaveLength(0);
    });

    it('rejects displayName longer than 100 chars', async () => {
      const errors = await validate(plainToInstance(UpdateProfileDto, { displayName: 'x'.repeat(101) }));
      expect(errors.length).toBeGreaterThan(0);
      expect(errors[0].property).toBe('displayName');
    });

    it('rejects bio longer than 500 chars', async () => {
      const errors = await validate(plainToInstance(UpdateProfileDto, { bio: 'y'.repeat(501) }));
      expect(errors.length).toBeGreaterThan(0);
      expect(errors[0].property).toBe('bio');
    });
  });
});
