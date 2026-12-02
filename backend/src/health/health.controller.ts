import { Controller, Get, HttpException, HttpStatus, Inject, Optional } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import type Redis from 'ioredis';
import { PG_POOL, REDIS_CLIENT } from '../database/database.module';
import type { Pool } from 'pg';
@Controller('health')
export class HealthController {
  constructor(
    @Inject(PG_POOL) private readonly pool: Pool,
    @Optional() @Inject(REDIS_CLIENT) private readonly redis: Redis | null,
    private readonly config: ConfigService,
  ) {}
  @Get()
  async check() {
    // `db` is 'ok' ONLY when a real `SELECT 1` succeeds against Postgres.
    // No DATABASE_URL -> 'unreachable' (no query is even attempted, so a
    // missing DB can never be reported as healthy). Same rule for Redis:
    // `redis` is 'ok' only on a real PONG, 'not_configured' when REDIS_URL
    // is unset, 'unreachable' when it is set but Redis does not answer.
    const { db, redis } = await this.dependencyStatus();
    return { status: 'ok', service: 'blablax-backend', version: '0.1.0', db, redis, timestamp: new Date().toISOString() };
  }

  /** Liveness (Phase 9–10): the process is up. Never checks dependencies. */
  @Get('live')
  live() {
    return { status: 'ok', service: 'blablax-backend', timestamp: new Date().toISOString() };
  }

  /**
   * Readiness (Phase 9–10): the process can serve traffic. A dependency
   * counts against readiness ONLY when it is configured: an unset
   * DATABASE_URL / REDIS_URL means the in-memory mode is the intended
   * mode (see main.ts warnings), so readiness stays 200; a configured
   * but unreachable dependency makes readiness 503 with the detail.
   */
  @Get('ready')
  async ready() {
    const { db, redis } = await this.dependencyStatus();
    const dbBad = this.config.get<string>('databaseUrl') ? db !== 'ok' : false;
    const redisBad = this.redis ? redis !== 'ok' : false;
    const ready = !dbBad && !redisBad;
    const body = {
      status: ready ? 'ready' : 'not_ready',
      service: 'blablax-backend',
      db,
      redis,
      timestamp: new Date().toISOString(),
    };
    if (!ready) throw new HttpException(body, HttpStatus.SERVICE_UNAVAILABLE);
    return body;
  }

  private async dependencyStatus(): Promise<{ db: string; redis: string }> {
    let db = 'unreachable';
    if (this.config.get<string>('databaseUrl')) {
      try { await this.pool.query('SELECT 1'); db = 'ok'; } catch { db = 'unreachable'; }
    }
    let redis = 'not_configured';
    if (this.redis) {
      try { redis = (await this.redis.ping()) === 'PONG' ? 'ok' : 'unreachable'; } catch { redis = 'unreachable'; }
    }
    return { db, redis };
  }
}
