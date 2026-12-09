import { Module, forwardRef } from '@nestjs/common';
import { JwtModule } from '@nestjs/jwt';
import { ConfigService } from '@nestjs/config';
import { MessagesService } from './messages.service';
import { MessagesController } from './messages.controller';
import { AskAiController } from './ask-ai.controller';
import { StarredController } from './starred.controller';
import { MessageSearchController } from './message-search.controller';
import { ConversationsModule } from '../conversations/conversations.module';
import { MediaModule } from '../media/media.module';
import { NotificationsModule } from '../notifications/notifications.module';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';
import { DatabaseModule } from '../database/database.module';
import { ObservabilityModule } from '../common/observability/observability.module';
import { RealtimeModule } from '../realtime/realtime.module';
// forwardRef: RealtimeModule imports MessagesModule (the gateway drains
// the offline queue through MessagesService), so the two modules depend
// on each other — forwardRef on both sides resolves it.
// AiModule is imported for the @AI MentionService only: MessagesService
// injects it (forwardRef, @Optional) to answer mentions. AiModule does
// NOT import MessagesModule, so there is no module cycle.
import { AiModule } from '../ai/ai.module';
@Module({ imports: [DatabaseModule, ConversationsModule, MediaModule, NotificationsModule, ObservabilityModule, forwardRef(() => RealtimeModule), forwardRef(() => AiModule), JwtModule.registerAsync({ inject: [ConfigService], useFactory: (c: ConfigService) => ({ secret: c.get('jwt.accessSecret') }) })], controllers: [MessagesController, AskAiController, StarredController, MessageSearchController], providers: [MessagesService, JwtAuthGuard], exports: [MessagesService] })
export class MessagesModule {}
