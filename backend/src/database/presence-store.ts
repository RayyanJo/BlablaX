/**
 * BlablaX — Presence store (Phase 3–4).
 *
 * Interface + two implementations:
 *  - `RedisPresenceStore` — used when `REDIS_URL` is set. One Redis hash
 *    `blablax:presence:sockets` maps userId -> live socket count (HINCRBY,
 *    atomic across instances). A user is online while the count is >= 1.
 *    A second hash `blablax:presence:lastseen` records the ISO timestamp
 *    when the user's last socket disconnects (written only then, cleared
 *    on reconnect); `lastSeenAt` returns null while online or never seen.
 *    Presence therefore survives a single-instance restart only if the
 *    sockets reconnect (counts are per live connection, not durable
 *    sessions) — but it IS shared across horizontally scaled instances,
 *    which the in-memory store cannot do.
 *  - `InMemoryPresenceStore` — clearly-labelled fallback when no REDIS_URL
 *    is set. Presence is process-local and lost on restart.
 *
 * Errors from Redis are NOT swallowed into a fake "online": write
 * methods throw (the gateway logs and continues). The READ methods
 * (`isOnline`, `lastSeenAt`, `listOnline`) never throw: while Redis
 * is down they degrade gracefully (`false` / `null` / `[]`) so a
 * caller never gets a 500 for a presence fact Redis did not confirm.
 * `GET /users/:id/presence` relies on this (see users.controller.ts).
 */
import type Redis from 'ioredis';

export interface PresenceStore {
  /** Record one live socket for a user. */
  markOnline(userId: string, socketId: string): Promise<void>;
  /** Remove one live socket for a user. */
  markOffline(userId: string, socketId: string): Promise<void>;
  isOnline(userId: string): Promise<boolean>;
  listOnline(): Promise<string[]>;
  /**
   * When the user was last seen online. Null while the user is online
   * and null when the user has never been seen (no record): the
   * timestamp is written only when the user's LAST socket disconnects.
   */
  lastSeenAt(userId: string): Promise<Date | null>;
}

const REDIS_PRESENCE_KEY = 'blablax:presence:sockets';
const REDIS_LAST_SEEN_KEY = 'blablax:presence:lastseen';

export class InMemoryPresenceStore implements PresenceStore {
  private readonly presence = new Map<string, Set<string>>(); // userId -> socketIds
  private readonly lastSeen = new Map<string, Date>(); // userId -> last disconnect

  async markOnline(userId: string, socketId: string): Promise<void> {
    const set = this.presence.get(userId) || new Set<string>();
    set.add(socketId); this.presence.set(userId, set);
    this.lastSeen.delete(userId); // online again: no "last seen" while online
  }
  async markOffline(userId: string, socketId: string): Promise<void> {
    const set = this.presence.get(userId); set?.delete(socketId);
    if (set && set.size === 0) { this.presence.delete(userId); this.lastSeen.set(userId, new Date()); }
  }
  async isOnline(userId: string): Promise<boolean> { return this.presence.has(userId); }
  async listOnline(): Promise<string[]> { return [...this.presence.keys()]; }
  async lastSeenAt(userId: string): Promise<Date | null> {
    if (this.presence.has(userId)) return null;
    return this.lastSeen.get(userId) ?? null;
  }
}

export class RedisPresenceStore implements PresenceStore {
  constructor(private readonly redis: Redis) {}

  async markOnline(userId: string, _socketId: string): Promise<void> {
    await this.redis.hincrby(REDIS_PRESENCE_KEY, userId, 1);
    await this.redis.hdel(REDIS_LAST_SEEN_KEY, userId); // online again
  }
  async markOffline(userId: string, _socketId: string): Promise<void> {
    const remaining = await this.redis.hincrby(REDIS_PRESENCE_KEY, userId, -1);
    if (remaining <= 0) {
      await this.redis.hdel(REDIS_PRESENCE_KEY, userId);
      await this.redis.hset(REDIS_LAST_SEEN_KEY, userId, new Date().toISOString());
    }
  }
  async isOnline(userId: string): Promise<boolean> {
    try {
      return (await this.redis.hexists(REDIS_PRESENCE_KEY, userId)) === 1;
    } catch {
      // Redis down: never a fake "online", never a throw — the caller
      // (presence endpoint, gateway) treats the user as offline.
      return false;
    }
  }
  async listOnline(): Promise<string[]> {
    try {
      // `await` (not a bare return) so a rejected promise is caught here.
      return await this.redis.hkeys(REDIS_PRESENCE_KEY);
    } catch {
      return [];
    }
  }
  async lastSeenAt(userId: string): Promise<Date | null> {
    try {
      if (await this.isOnline(userId)) return null;
      const raw = await this.redis.hget(REDIS_LAST_SEEN_KEY, userId);
      return raw ? new Date(raw) : null;
    } catch {
      return null;
    }
  }
}
