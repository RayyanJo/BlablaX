/**
 * BlablaX — Offline message queue store (Phase 3–4).
 *
 * Interface + two implementations:
 *  - `RedisOfflineQueueStore` — used when `REDIS_URL` is set. One Redis
 *    list per recipient (`blablax:offline-queue:<userId>`); LPUSH + RPOP
 *    gives FIFO order and `drain()` pops atomically one message at a time,
 *    so a message is never lost between "read" and "delete" and is
 *    delivered at most once per drain. Queued messages survive a backend
 *    restart (Redis `appendonly` in docker-compose) — they do NOT survive
 *    Redis data loss.
 *  - `InMemoryOfflineQueueStore` — clearly-labelled fallback when no
 *    REDIS_URL is set. Queued messages are process-local and lost on
 *    restart; the gateway still drains them on reconnect within one run.
 *
 * A Redis failure throws (logged by the caller); it is never silently
 * downgraded to the in-memory queue, so a "queued" claim always means
 * the message is actually in the store that was selected at boot.
 */
import type Redis from 'ioredis';
import type { Message } from '../messages/messages.service';

export interface QueuedMessage { message: Message; queuedAt: Date; reason: 'recipient_offline'; }

export interface OfflineQueueStore {
  enqueue(recipientId: string, message: Message): Promise<void>;
  /** Remove and return all queued messages for a recipient, oldest first. */
  drain(recipientId: string): Promise<Message[]>;
  /** Number of messages currently queued for a recipient (0 when none). */
  size(recipientId: string): Promise<number>;
}

export class InMemoryOfflineQueueStore implements OfflineQueueStore {
  private readonly queue = new Map<string, QueuedMessage[]>(); // keyed by recipient userId

  async enqueue(recipientId: string, message: Message): Promise<void> {
    const q = this.queue.get(recipientId) || [];
    q.push({ message, queuedAt: new Date(), reason: 'recipient_offline' });
    this.queue.set(recipientId, q);
  }
  async drain(recipientId: string): Promise<Message[]> {
    const q = this.queue.get(recipientId) || [];
    this.queue.delete(recipientId);
    return q.map((x) => x.message);
  }
  async size(recipientId: string): Promise<number> { return this.queue.get(recipientId)?.length ?? 0; }
}

export class RedisOfflineQueueStore implements OfflineQueueStore {
  constructor(private readonly redis: Redis) {}

  private key(recipientId: string): string { return `blablax:offline-queue:${recipientId}`; }

  async enqueue(recipientId: string, message: Message): Promise<void> {
    const payload = JSON.stringify({ message, queuedAt: new Date().toISOString(), reason: 'recipient_offline' });
    await this.redis.lpush(this.key(recipientId), payload);
  }
  async drain(recipientId: string): Promise<Message[]> {
    const out: Message[] = [];
    for (;;) {
      const raw = await this.redis.rpop(this.key(recipientId));
      if (raw === null) break;
      try { out.push((JSON.parse(raw) as QueuedMessage).message); }
      catch { /* corrupt entry: skipped, not re-queued; continue draining */ }
    }
    return out;
  }
  async size(recipientId: string): Promise<number> { return this.redis.llen(this.key(recipientId)); }
}
