import { Module } from '@nestjs/common';
import { JwtModule } from '@nestjs/jwt';
import { ConfigService } from '@nestjs/config';
import { CallsService } from './calls.service';
import { CallsController } from './calls.controller';
import { ConversationsModule } from '../conversations/conversations.module';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';

/** Calls module (Phase 9–10): signalling + call state; LiveKit media is design-only. */
@Module({
  imports: [
    ConversationsModule,
    JwtModule.registerAsync({
      inject: [ConfigService],
      useFactory: (c: ConfigService) => ({ secret: c.get('jwt.accessSecret') }),
    }),
  ],
  controllers: [CallsController],
  providers: [CallsService, JwtAuthGuard],
  exports: [CallsService],
})
export class CallsModule {}
