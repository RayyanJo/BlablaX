/**
 * BlablaX — Presence degradation spec (Round 1).
 *
 * While Redis is down, presence reads must NEVER throw (the live
 * `GET /users/:id/presence` 500'd): `isOnline` -> false,
 * `lastSeenAt` -> null, `listOnline` -> [], and the controller's
 * `presenceFor` returns the graceful `{ online: false, lastSeenAt: null }`
 * shape instead of a 500. Writes (`markOnline`/`markOffline`) still
 * throw — the realtime gateway logs and continues for those.
 *
 * No live Redis needed: the store is fed a stub client whose methods
 * reject, exactly like ioredis does when the server is unreachable.
 */
import { InMemoryPresenceStore, RedisPresenceStore } from './presence-store';
import { UsersController } from '../users/users.controller';
import type { UsersService } from '../users/users.service';

function rejectingRedis(): any {
  const boom = async (): Promise<never> => { throw new Error('ECONNREFUSED'); };
  return { hexists: boom, hget: boom, hkeys: boom, hincrby: boom, hdel: boom, hset: boom };
}

function stubRedis(overrides: Record<string, (...args: any[]) => any> = {}): any {
  return {
    hexists: async () => 0,
    hget: async () => null,
    hkeys: async () => [],
    hincrby: async () => 0,
    hdel: async () => 0,
    hset: async () => 0,
    ...overrides,
  };
}

describe('RedisPresenceStore — Redis down', () => {
  it('isOnline returns false (not a throw) when Redis rejects', async () => {
    const store = new RedisPresenceStore(rejectingRedis());
    await expect(store.isOnline('user-1')).resolves.toBe(false);
  });

  it('lastSeenAt returns null (not a throw) when Redis rejects', async () => {
    const store = new RedisPresenceStore(rejectingRedis());
    await expect(store.lastSeenAt('user-1')).resolves.toBeNull();
  });

  it('listOnline returns [] (not a throw) when Redis rejects', async () => {
    const store = new RedisPresenceStore(rejectingRedis());
    await expect(store.listOnline()).resolves.toEqual([]);
  });

  it('presenceFor returns the graceful offline shape when the store throws', async () => {
    const throwingStore = {
      markOnline: async () => undefined,
      markOffline: async () => undefined,
      isOnline: async (): Promise<boolean> => { throw new Error('ECONNREFUSED'); },
      listOnline: async (): Promise<string[]> => { throw new Error('ECONNREFUSED'); },
      lastSeenAt: async (): Promise<Date | null> => { throw new Error('ECONNREFUSED'); },
    };
    const controller = new UsersController({} as unknown as UsersService, throwingStore);
    await expect(controller.presenceFor('user-1')).resolves.toEqual({
      userId: 'user-1',
      online: false,
      lastSeenAt: null,
    });
  });
});

describe('RedisPresenceStore — Redis up (stub)', () => {
  it('isOnline / lastSeenAt / listOnline read through the stub', async () => {
    const store = new RedisPresenceStore(stubRedis({
      hexists: async () => 1,
      hkeys: async () => ['user-1'],
    }));
    await expect(store.isOnline('user-1')).resolves.toBe(true);
    await expect(store.lastSeenAt('user-1')).resolves.toBeNull(); // online -> null
    await expect(store.listOnline()).resolves.toEqual(['user-1']);
  });

  it('lastSeenAt returns the stored timestamp when offline', async () => {
    const store = new RedisPresenceStore(stubRedis({
      hexists: async () => 0,
      hget: async () => '2026-12-08T20:00:00.000Z',
    }));
    await expect(store.lastSeenAt('user-1')).resolves.toEqual(new Date('2026-12-08T20:00:00.000Z'));
  });
});

describe('InMemoryPresenceStore — unchanged behaviour', () => {
  it('tracks online/offline and last-seen', async () => {
    const store = new InMemoryPresenceStore();
    await expect(store.isOnline('u')).resolves.toBe(false);
    await store.markOnline('u', 's1');
    await expect(store.isOnline('u')).resolves.toBe(true);
    await expect(store.lastSeenAt('u')).resolves.toBeNull();
    await store.markOffline('u', 's1');
    await expect(store.isOnline('u')).resolves.toBe(false);
    const seen = await store.lastSeenAt('u');
    expect(seen).toBeInstanceOf(Date);
  });
});
