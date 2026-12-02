/**
 * BlablaX — Redis integration tests (Phase 3–4).
 *
 * These run ONLY when a real Redis is reachable via REDIS_URL:
 *  - REDIS_URL unset  -> the whole suite is skipped (`describe.skip`).
 *  - REDIS_URL set but unreachable -> `beforeAll` records the failure and
 *    every test logs a SKIP message and returns (no failure).
 *  - REDIS_URL reachable -> RedisPresenceStore + RedisOfflineQueueStore are
 *    exercised end-to-end (presence counts, FIFO queue, drain-once).
 *
 * Test keys are namespaced under `blablax:test:<uuid>:` and deleted in
 * `afterAll`, so they never collide with app data.
 * Run:  REDIS_URL=redis://localhost:6379 npm test -- redis.integration
 */
import { randomUUID } from 'crypto';
import Redis from 'ioredis';
import { RedisPresenceStore } from './presence-store';
import { RedisOfflineQueueStore } from './offline-queue-store';
import { MessageType } from '../messages/dto';

const redisUrl = process.env.REDIS_URL || '';
const describeIfRedis = redisUrl ? describe : describe.skip;

describeIfRedis('Redis presence + offline queue (integration — requires reachable REDIS_URL)', () => {
  let redis: Redis;
  let redisUp = false;
  let presence: RedisPresenceStore;
  let queue: RedisOfflineQueueStore;
  const ns = `blablax:test:${randomUUID()}`;
  const userA = `${ns}:user-a`;
  const userB = `${ns}:user-b`;

  beforeAll(async () => {
    redis = new Redis(redisUrl, { lazyConnect: true, maxRetriesPerRequest: 1, connectTimeout: 2000, retryStrategy: () => null });
    redis.on('error', () => undefined); // errors surface as rejected commands, not crashes
    try {
      expect(await redis.ping()).toBe('PONG');
      redisUp = true;
    } catch (err) {
      console.log(`SKIP: Redis integration tests skipped — REDIS_URL is set but Redis is unreachable: ${(err as Error).message}`);
    }
    presence = new RedisPresenceStore(redis);
    queue = new RedisOfflineQueueStore(redis);
  });

  afterAll(async () => {
    if (redisUp) {
      // Remove every key this suite created (presence hash entries + queues).
      await redis.hdel('blablax:presence:sockets', userA, userB).catch(() => undefined);
      await redis.del(`blablax:offline-queue:${userA}`, `blablax:offline-queue:${userB}`).catch(() => undefined);
    }
    redis.disconnect();
  });

  function skipIfDown(testName: string): boolean {
    if (!redisUp) { console.log(`SKIP: ${testName} — no reachable Redis (REDIS_URL is set but PING failed).`); return true; }
    return false;
  }

  it('presence: socket counts, online/offline, listOnline', async () => {
    if (skipIfDown('presence')) return;
    await presence.markOnline(userA, 'socket-1');
    await presence.markOnline(userA, 'socket-2');
    await presence.markOnline(userB, 'socket-1');
    expect(await presence.isOnline(userA)).toBe(true);
    expect(await presence.listOnline()).toEqual(expect.arrayContaining([userA, userB]));
    await presence.markOffline(userA, 'socket-1');
    expect(await presence.isOnline(userA)).toBe(true); // one socket left
    await presence.markOffline(userA, 'socket-2');
    expect(await presence.isOnline(userA)).toBe(false);
    expect(await presence.listOnline()).toEqual([userB]);
    await presence.markOffline(userB, 'socket-1');
    expect(await presence.isOnline(userB)).toBe(false);
  });

  it('offline queue: FIFO order, drain-once, size', async () => {
    if (skipIfDown('offline queue')) return;
    const m1 = { id: 'm1', conversationId: 'c1', senderId: userA, type: MessageType.TEXT, content: 'one', createdAt: new Date(), readBy: [userA] };
    const m2 = { id: 'm2', conversationId: 'c1', senderId: userA, type: MessageType.TEXT, content: 'two', createdAt: new Date(), readBy: [userA] };
    await queue.enqueue(userB, m1);
    await queue.enqueue(userB, m2);
    expect(await queue.size(userB)).toBe(2);
    const drained = await queue.drain(userB);
    expect(drained.map((m) => m.id)).toEqual(['m1', 'm2']); // oldest first
    expect(await queue.size(userB)).toBe(0);
    expect(await queue.drain(userB)).toEqual([]); // drained once
  });
});
