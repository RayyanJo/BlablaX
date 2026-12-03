import { Module, forwardRef } from '@nestjs/common';
import { JwtModule } from '@nestjs/jwt';
import { ConfigService } from '@nestjs/config';
import { RealtimeGateway } from './realtime.gateway';
import { MessagesModule } from '../messages/messages.module';
import { ConversationsModule } from '../conversations/conversations.module';
import { DatabaseModule } from '../database/database.module';
import { REALTIME_EMITTER } from './realtime-emitter';
// forwardRef: MessagesModule imports RealtimeModule (for the
// REALTIME_EMITTER token MessagesService emits through), so the two
// modules depend on each other — forwardRef on both sides resolves it.
// ConversationsModule is imported so the gateway can verify room
// membership before letting a socket join a conversation room.
@Module({ imports: [DatabaseModule, ConversationsModule, forwardRef(() => MessagesModule), JwtModule.registerAsync({ inject: [ConfigService], useFactory: (c: ConfigService) => ({ secret: c.get('jwt.accessSecret') }) })], providers: [RealtimeGateway, { provide: REALTIME_EMITTER, useExisting: RealtimeGateway }], exports: [RealtimeGateway, REALTIME_EMITTER] })
export class RealtimeModule {}
