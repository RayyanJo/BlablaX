/**
 * BlablaX — Redis client factory (Phase 3–4).
 *
 * Returns `null` when no `REDIS_URL` is configured — callers then use the
 * in-memory stores and MUST NOT claim Redis persistence. When a URL is set
 * the client is created lazily (`lazyConnect`) so constructing it never
 * blocks boot; the first command connects. `retryStrategy: () => null`
 * means a dead Redis fails fast instead of retrying forever and hanging
 * requests/health checks; `maxRetriesPerRequest: 1` bounds each command.
 * The `error` listener exists so a connection failure is logged instead
 * of crashing the process as an unhandled EventEmitter error.
 */
import { Logger } from '@nestjs/common';
import Redis from 'ioredis';

const logger = new Logger('Redis');

export function createRedisClient(redisUrl: string): Redis | null {
  if (!redisUrl) return null;
  const client = new Redis(redisUrl, {
    lazyConnect: true,
    maxRetriesPerRequest: 1,
    connectTimeout: 2000,
    retryStrategy: () => null, // fail fast; never retry forever
    enableReadyCheck: true,
  });
  client.on('error', (err) => logger.warn(`Redis client error: ${err.message}`));
  return client;
}
