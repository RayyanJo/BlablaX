import { Inject, Logger, Module, OnModuleDestroy, Optional } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { Pool } from 'pg';
import type Redis from 'ioredis';
import { createRedisClient } from './redis-client';
import { PgUserRepository, PgConversationRepository, PgMessageRepository, PgSessionRepository, PgMediaRepository, PgPushDeviceRepository, PgStarredMessageRepository, PgStoryRepository } from './pg-repositories';
import { InMemoryUserRepository, InMemoryConversationRepository, InMemoryMessageRepository, InMemorySessionRepository, InMemoryMediaRepository, InMemoryPushDeviceRepository, InMemoryStarredMessageRepository, InMemoryStoryRepository } from './in-memory-repositories';
import { InMemoryPresenceStore, RedisPresenceStore } from './presence-store';
import { InMemoryOfflineQueueStore, RedisOfflineQueueStore } from './offline-queue-store';
import { USER_REPOSITORY, CONVERSATION_REPOSITORY, MESSAGE_REPOSITORY, SESSION_REPOSITORY, MEDIA_REPOSITORY, PUSH_DEVICE_REPOSITORY, STARRED_REPOSITORY, STORY_REPOSITORY, PRESENCE_STORE, OFFLINE_QUEUE_STORE } from './repositories';
import type { MessageRepository } from './repositories';

/**
 * Persistence wiring (Phase 3–4).
 *
 * Selection rule — evaluated once at boot from env, never per request:
 *  - `DATABASE_URL` set    -> real Postgres repositories (`Pg*`, pool below).
 *  - `DATABASE_URL` unset  -> clearly-labelled in-memory repositories.
 *    Data does NOT survive a restart in that mode; main.ts logs a loud
 *    warning at boot. /health reports `db: ok` ONLY when `SELECT 1`
 *    succeeds against a real Postgres.
 *  - `REDIS_URL` set       -> Redis presence + offline queue (ioredis).
 *  - `REDIS_URL` unset     -> in-memory presence + offline queue.
 *    Nothing claims Redis persistence in that mode.
 *
 * The pg Pool is created lazily: constructing it opens NO connection, so
 * the app boots and tests run with no live DB. A query against an
 * unreachable DB throws a real driver error (never a fake success).
 */
export const PG_POOL = 'PG_POOL';
export const REDIS_CLIENT = 'REDIS_CLIENT';

export function isDatabaseConfigured(cfg: ConfigService): boolean {
  return !!cfg.get<string>('databaseUrl');
}
export function isRedisConfigured(cfg: ConfigService): boolean {
  return !!cfg.get<string>('redisUrl');
}

@Module({
  providers: [
    {
      provide: PG_POOL,
      useFactory: (cfg: ConfigService) =>
        new Pool({ connectionString: cfg.get<string>('databaseUrl') || undefined, max: 10, connectionTimeoutMillis: 5000 }),
      inject: [ConfigService],
    },
    {
      provide: REDIS_CLIENT,
      useFactory: (cfg: ConfigService) => createRedisClient(cfg.get<string>('redisUrl') || ''),
      inject: [ConfigService],
    },
    {
      provide: USER_REPOSITORY,
      useFactory: (pool: Pool, cfg: ConfigService) => (isDatabaseConfigured(cfg) ? new PgUserRepository(pool) : new InMemoryUserRepository()),
      inject: [PG_POOL, ConfigService],
    },
    {
      provide: CONVERSATION_REPOSITORY,
      useFactory: (pool: Pool, cfg: ConfigService) => (isDatabaseConfigured(cfg) ? new PgConversationRepository(pool) : new InMemoryConversationRepository()),
      inject: [PG_POOL, ConfigService],
    },
    {
      provide: MESSAGE_REPOSITORY,
      useFactory: (pool: Pool, cfg: ConfigService) => (isDatabaseConfigured(cfg) ? new PgMessageRepository(pool) : new InMemoryMessageRepository()),
      inject: [PG_POOL, ConfigService],
    },
    {
      provide: SESSION_REPOSITORY,
      useFactory: (pool: Pool, cfg: ConfigService) => (isDatabaseConfigured(cfg) ? new PgSessionRepository(pool) : new InMemorySessionRepository()),
      inject: [PG_POOL, ConfigService],
    },
    {
      provide: MEDIA_REPOSITORY,
      useFactory: (pool: Pool, cfg: ConfigService) => (isDatabaseConfigured(cfg) ? new PgMediaRepository(pool) : new InMemoryMediaRepository()),
      inject: [PG_POOL, ConfigService],
    },
    {
      provide: PUSH_DEVICE_REPOSITORY,
      useFactory: (pool: Pool, cfg: ConfigService) => (isDatabaseConfigured(cfg) ? new PgPushDeviceRepository(pool) : new InMemoryPushDeviceRepository()),
      inject: [PG_POOL, ConfigService],
    },
    {
      // In-memory stars need the shared message repository so listStarred
      // can return the message row (and filter soft-deleted rows), exactly
      // like the Pg join does. The Pg implementation needs only the pool.
      provide: STARRED_REPOSITORY,
      useFactory: (pool: Pool, cfg: ConfigService, messages: MessageRepository) =>
        isDatabaseConfigured(cfg) ? new PgStarredMessageRepository(pool) : new InMemoryStarredMessageRepository(messages),
      inject: [PG_POOL, ConfigService, MESSAGE_REPOSITORY],
    },
    {
      provide: STORY_REPOSITORY,
      useFactory: (pool: Pool, cfg: ConfigService) => (isDatabaseConfigured(cfg) ? new PgStoryRepository(pool) : new InMemoryStoryRepository()),
      inject: [PG_POOL, ConfigService],
    },
    {
      provide: PRESENCE_STORE,
      useFactory: (redis: Redis | null) => (redis ? new RedisPresenceStore(redis) : new InMemoryPresenceStore()),
      inject: [REDIS_CLIENT],
    },
    {
      provide: OFFLINE_QUEUE_STORE,
      useFactory: (redis: Redis | null) => (redis ? new RedisOfflineQueueStore(redis) : new InMemoryOfflineQueueStore()),
      inject: [REDIS_CLIENT],
    },
  ],
  exports: [PG_POOL, REDIS_CLIENT, USER_REPOSITORY, CONVERSATION_REPOSITORY, MESSAGE_REPOSITORY, SESSION_REPOSITORY, MEDIA_REPOSITORY, PUSH_DEVICE_REPOSITORY, STARRED_REPOSITORY, STORY_REPOSITORY, PRESENCE_STORE, OFFLINE_QUEUE_STORE],
})
export class DatabaseModule implements OnModuleDestroy {
  private readonly logger = new Logger(DatabaseModule.name);
  constructor(
    @Inject(PG_POOL) private readonly pool: Pool,
    @Optional() @Inject(REDIS_CLIENT) private readonly redis: Redis | null,
  ) {}
  async onModuleDestroy(): Promise<void> {
    await this.pool.end().catch(() => undefined);
    // disconnect() is safe even if the lazy client never connected.
    this.redis?.disconnect();
    this.logger.debug('DatabaseModule destroyed (pool closed, redis disconnected)');
  }
}
