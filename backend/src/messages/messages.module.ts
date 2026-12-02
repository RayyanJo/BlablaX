import { Module } from '@nestjs/common';
import { JwtModule } from '@nestjs/jwt';
import { ConfigService } from '@nestjs/config';
import { MessagesService } from './messages.service';
import { MessagesController } from './messages.controller';
import { MessageSearchController } from './message-search.controller';
import { ConversationsModule } from '../conversations/conversations.module';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';
import { DatabaseModule } from '../database/database.module';
import { ObservabilityModule } from '../common/observability/observability.module';
@Module({ imports: [DatabaseModule, ConversationsModule, ObservabilityModule, JwtModule.registerAsync({ inject: [ConfigService], useFactory: (c: ConfigService) => ({ secret: c.get('jwt.accessSecret') }) })], controllers: [MessagesController, MessageSearchController], providers: [MessagesService, JwtAuthGuard], exports: [MessagesService] })
export class MessagesModule {}
