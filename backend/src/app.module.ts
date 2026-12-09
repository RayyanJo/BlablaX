import { Module } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import configuration from './config/configuration';
import { DatabaseModule } from './database/database.module';
import { HealthModule } from './health/health.module';
import { AuthModule } from './auth/auth.module';
import { UsersModule } from './users/users.module';
import { ConversationsModule } from './conversations/conversations.module';
import { MessagesModule } from './messages/messages.module';
import { MediaModule } from './media/media.module';
import { StoriesModule } from './stories/stories.module';
import { RealtimeModule } from './realtime/realtime.module';
import { AiModule } from './ai/ai.module';
import { AdminModule } from './admin/admin.module';
import { CommunitiesModule } from './communities/communities.module';
import { E2eeModule } from './e2ee/e2ee.module';
import { CallsModule } from './calls/calls.module';
import { NotificationsModule } from './notifications/notifications.module';
import { ObservabilityModule } from './common/observability/observability.module';
import { SecurityModule } from './common/security/security.module';
import { MemoryModule } from './memory/memory.module';
@Module({
  imports: [ConfigModule.forRoot({ isGlobal: true, load: [configuration] }), DatabaseModule, HealthModule, AuthModule, UsersModule, ConversationsModule, MessagesModule, MediaModule, StoriesModule, RealtimeModule, AiModule, AdminModule, CommunitiesModule, E2eeModule, CallsModule, NotificationsModule, ObservabilityModule, SecurityModule, MemoryModule],
})
export class AppModule {}
