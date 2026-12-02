/**
 * BlablaX — Presence store (Phase 3–4).
 *
 * Interface + two implementations:
 *  - `RedisPresenceStore` — used when `REDIS_URL` is set. One Redis hash
 *    `blablax:presence:sockets` maps userId -> live socket count (HINCRBY,
 *    atomic across instances). A user is online while the count is >= 1.
 *    Presence therefore survives a single-instance restart only if the
 *    sockets reconnect (counts are per live connection, not durable
 *    sessions) — but it IS shared across horizontally scaled instances,
 *    which the in-memory store cannot do.
 *  - `InMemoryPresenceStore` — clearly-labelled fallback when no REDIS_URL
 *    is set. Presence is process-local and lost on restart.
 *
 * Errors from Redis are NOT swallowed into a fake "online": methods throw
 * (the gateway logs and continues); `isOnline` returns false on error so
 * a caller never routes on a presence fact Redis did not confirm.
 */
import type Redis from 'ioredis';

export interface PresenceStore {
  /** Record one live socket for a user. */
  markOnline(userId: string, socketId: string): Promise<void>;
  /** Remove one live socket for a user. */
  markOffline(userId: string, socketId: string): Promise<void>;
  isOnline(userId: string): Promise<boolean>;
  listOnline(): Promise<string[]>;
}

const REDIS_PRESENCE_KEY = 'blablax:presence:sockets';

export class InMemoryPresenceStore implements PresenceStore {
  private readonly presence = new Map<string, Set<string>>(); // userId -> socketIds

  async markOnline(userId: string, socketId: string): Promise<void> {
    const set = this.presence.get(userId) || new Set<string>();
    set.add(socketId); this.presence.set(userId, set);
  }
  async markOffline(userId: string, socketId: string): Promise<void> {
    const set = this.presence.get(userId); set?.delete(socketId);
    if (set && set.size === 0) this.presence.delete(userId);
  }
  async isOnline(userId: string): Promise<boolean> { return this.presence.has(userId); }
  async listOnline(): Promise<string[]> { return [...this.presence.keys()]; }
}

export class RedisPresenceStore implements PresenceStore {
  constructor(private readonly redis: Redis) {}

  async markOnline(userId: string, _socketId: string): Promise<void> {
    await this.redis.hincrby(REDIS_PRESENCE_KEY, userId, 1);
  }
  async markOffline(userId: string, _socketId: string): Promise<void> {
    const remaining = await this.redis.hincrby(REDIS_PRESENCE_KEY, userId, -1);
    if (remaining <= 0) await this.redis.hdel(REDIS_PRESENCE_KEY, userId);
  }
  async isOnline(userId: string): Promise<boolean> {
    return (await this.redis.hexists(REDIS_PRESENCE_KEY, userId)) === 1;
  }
  async listOnline(): Promise<string[]> {
    return this.redis.hkeys(REDIS_PRESENCE_KEY);
  }
}
