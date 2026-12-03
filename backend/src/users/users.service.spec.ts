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
