/**
 * BlablaX — AI Gateway: rate limiting (token-bucket, in-memory).
 *
 * Pure logic, no I/O. The gateway service instantiates one limiter per
 * (user, model) scope. Production deployments replace the in-memory
 * store with Redis (same interface, see `RateLimitStore`) so limits are
 * enforced consistently across horizontally-scaled gateway instances.
 * An in-memory limiter on a single instance is NOT sufficient for a
 * multi-instance deployment — that is a documented limitation, not a
 * silent behaviour change.
 */

export interface RateLimitResult {
  allowed: boolean;
  /** Remaining burst capacity after this request. */
  remaining: number;
  /** Milliseconds until the next token is available (0 when allowed). */
  retryAfterMs: number;
  limit: number;
}

export interface RateLimitStore {
  get(key: string): Promise<number | null>;
  set(key: string, value: number, ttlMs: number): Promise<void>;
}

/** In-memory store for single-instance dev / tests. */
export class InMemoryRateLimitStore implements RateLimitStore {
  private readonly values = new Map<string, { value: number; expiresAt: number }>();

  async get(key: string): Promise<number | null> {
    const entry = this.values.get(key);
    if (!entry) return null;
    if (Date.now() > entry.expiresAt) {
      this.values.delete(key);
      return null;
    }
    return entry.value;
  }

  async set(key: string, value: number, ttlMs: number): Promise<void> {
    this.values.set(key, { value, expiresAt: Date.now() + ttlMs });
  }
}

/**
 * Token bucket: `capacity` tokens, refilled at `refillPerSecond`.
 * Each chat request consumes 1 token; streaming requests consume 1
 * token at start (token usage is metered separately by UsageService).
 */
export class TokenBucketRateLimiter {
  constructor(
    private readonly capacity: number,
    private readonly refillPerSecond: number,
    private readonly store: RateLimitStore = new InMemoryRateLimitStore(),
  ) {}

  private key(scope: string): string {
    return `ai:ratelimit:${scope}`;
  }

  async tryConsume(scope: string, tokens = 1): Promise<RateLimitResult> {
    const now = Date.now();
    const stored = await this.store.get(this.key(scope));
    // Stored value encodes remaining tokens * 1000 + last-refill timestamp
    // in a single number is fragile, so we keep a local timestamp map for
    // the in-memory path and document that the Redis implementation must
    // store (tokens, timestamp) as a hash. For correctness here we track
    // refill timestamps in-memory alongside the store.
    const lastRefill = this.lastRefillAt.get(scope) ?? now;
    const elapsedSec = Math.max(0, (now - lastRefill) / 1000);
    const available = Math.min(
      this.capacity,
      (stored ?? this.capacity) + elapsedSec * this.refillPerSecond,
    );
    this.lastRefillAt.set(scope, now);
    if (available < tokens) {
      const deficit = tokens - available;
      const retryAfterMs = Math.ceil((deficit / this.refillPerSecond) * 1000);
      await this.store.set(this.key(scope), available, 60_000);
      return { allowed: false, remaining: Math.floor(available), retryAfterMs, limit: this.capacity };
    }
    const remaining = available - tokens;
    await this.store.set(this.key(scope), remaining, 60_000);
    return { allowed: true, remaining: Math.floor(remaining), retryAfterMs: 0, limit: this.capacity };
  }

  private readonly lastRefillAt = new Map<string, number>();
}
