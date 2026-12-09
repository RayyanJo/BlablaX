/**
 * BlablaX — conversation-memory module (plan item 62).
 *
 * Wires MemoryService + its three controllers. The store follows the
 * backend's persistence split: Postgres (PgMemoryStore, migration
 * 011) when DATABASE_URL is set, otherwise the clearly-labelled
 * in-memory fallback. AiGatewayService, ConversationsService and
 * MessagesService are injected from their own modules (read-only use
 * — this module never modifies them).
 */
import { Module } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { JwtModule } from '@nestjs/jwt';
import type { Pool } from 'pg';
import { DatabaseModule, PG_POOL, isDatabaseConfigured } from '../database/database.module';
import { AiModule } from '../ai/ai.module';
import { ConversationsModule } from '../conversations/conversations.module';
import { MessagesModule } from '../messages/messages.module';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';
import { MemoryService } from './memory.service';
import { InMemoryMemoryStore, MEMORY_STORE, PgMemoryStore } from './memory.store';
import { ConversationMemoryController, GuestController, MemoryController } from './memory.controller';

@Module({
  imports: [
    DatabaseModule,
    AiModule,
    ConversationsModule,
    MessagesModule,
    JwtModule.registerAsync({ inject: [ConfigService], useFactory: (c: ConfigService) => ({ secret: c.get('jwt.accessSecret') }) }),
  ],
  controllers: [MemoryController, ConversationMemoryController, GuestController],
  providers: [
    MemoryService,
    JwtAuthGuard,
    {
      provide: MEMORY_STORE,
      useFactory: (pool: Pool, cfg: ConfigService) =>
        isDatabaseConfigured(cfg) ? new PgMemoryStore(pool) : new InMemoryMemoryStore(),
      inject: [PG_POOL, ConfigService],
    },
  ],
  exports: [MemoryService],
})
export class MemoryModule {}
