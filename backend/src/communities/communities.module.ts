import { Module } from '@nestjs/common';
import { JwtModule } from '@nestjs/jwt';
import { ConfigService } from '@nestjs/config';
import { CommunitiesService } from './communities.service';
import { CommunitiesController, ChannelsController } from './communities.controller';
import { ConversationsModule } from '../conversations/conversations.module';
import { MessagesModule } from '../messages/messages.module';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';

@Module({
  imports: [
    ConversationsModule,
    MessagesModule,
    JwtModule.registerAsync({ inject: [ConfigService], useFactory: (c: ConfigService) => ({ secret: c.get('jwt.accessSecret') }) }),
  ],
  controllers: [CommunitiesController, ChannelsController],
  providers: [CommunitiesService, JwtAuthGuard],
  exports: [CommunitiesService],
})
export class CommunitiesModule {}
