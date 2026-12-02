import { Module } from '@nestjs/common';
import { JwtModule } from '@nestjs/jwt';
import { ConfigService } from '@nestjs/config';
import { ConversationsService } from './conversations.service';
import { ConversationsController } from './conversations.controller';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';
import { DatabaseModule } from '../database/database.module';
@Module({ imports: [DatabaseModule, JwtModule.registerAsync({ inject: [ConfigService], useFactory: (c: ConfigService) => ({ secret: c.get('jwt.accessSecret') }) })], controllers: [ConversationsController], providers: [ConversationsService, JwtAuthGuard], exports: [ConversationsService] })
export class ConversationsModule {}
