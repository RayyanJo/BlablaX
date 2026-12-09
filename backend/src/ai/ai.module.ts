/**
 * BlablaX — AI module wiring (NestJS).
 *
 * Providers are registered as classes; the gateway resolves them by
 * name at runtime so new adapters can be added without changing the
 * gateway or controller. UsageService is backed by the Postgres
 * `ai_usage` table when DATABASE_URL is set (PgUsageStore, Phase 3–4)
 * and by the in-memory store otherwise (lost on restart — see
 * usage.service.ts). No adapter behaviour is changed here.
 *
 * Auth (Phase 5–8): AI routes are guarded by `AiAuthGuard` — the real
 * JwtAuthGuard (JWT verification) plus per-request plan loading from
 * the users repository, so quota checks use the caller's actual plan.
 * The old `AiAuthGuardPlaceholder` was deleted.
 */
import { Module } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { JwtModule } from '@nestjs/jwt';
import type { Pool } from 'pg';
import { AiGatewayService } from './ai-gateway.service';
import { AiController } from './ai.controller';
import { MentionService } from './mention.service';
import { AiAuthGuard } from './ai-auth.guard';
import { UsageService, InMemoryUsageStore } from './usage.service';
import { IMAGE_GENERATION_STORE, ImageGenerationService, InMemoryImageGenerationStore } from './image-generation.service';
import { MediaModule } from '../media/media.module';
import { PgImageGenerationStore } from '../database/pg-repositories';
import { AgentService } from './agents/agent.service';
import { AgentRuntimeService } from './agents/agent-runtime.service';
import { AgentsController } from './agents/agents.controller';
import { CouncilService } from './agents/council.service';
import { CouncilController } from './agents/council.controller';
import { TranscriptionService } from './transcription/transcription.service';
import { TranscriptionController } from './transcription/transcription.controller';
import { DatabaseModule, PG_POOL } from '../database/database.module';
import { PgUsageStore } from '../database/pg-repositories';
import { SubscriptionsModule } from '../subscriptions/subscriptions.module';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';
import { ObservabilityModule } from '../common/observability/observability.module';
import { MetricsService } from '../common/observability/metrics.service';

@Module({
  imports: [
    DatabaseModule,
    SubscriptionsModule,
    ObservabilityModule,
    MediaModule,
    JwtModule.registerAsync({ inject: [ConfigService], useFactory: (c: ConfigService) => ({ secret: c.get('jwt.accessSecret') }) }),
  ],
  controllers: [AiController, AgentsController, CouncilController, TranscriptionController],
  providers: [
    AiGatewayService,
    MentionService,
    TranscriptionService,
    ImageGenerationService,
    AgentService,
    AgentRuntimeService,
    CouncilService,
    JwtAuthGuard,
    AiAuthGuard,
    {
      // Image-generation quota store: Postgres when DATABASE_URL is
      // set (migration 009), in-memory otherwise — same split as
      // UsageService above.
      provide: IMAGE_GENERATION_STORE,
      useFactory: (pool: Pool, cfg: ConfigService) =>
        cfg.get<string>('databaseUrl') ? new PgImageGenerationStore(pool) : new InMemoryImageGenerationStore(),
      inject: [PG_POOL, ConfigService],
    },
    {
      provide: UsageService,
      useFactory: (pool: Pool, cfg: ConfigService, metrics: MetricsService) =>
        new UsageService(cfg.get<string>('databaseUrl') ? new PgUsageStore(pool) : new InMemoryUsageStore(), metrics),
      inject: [PG_POOL, ConfigService, MetricsService],
    },
  ],
  exports: [AiGatewayService, MentionService, AgentService, AgentRuntimeService, CouncilService, TranscriptionService, ImageGenerationService, UsageService],
})
export class AiModule {}
