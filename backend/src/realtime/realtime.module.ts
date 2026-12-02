import { Module } from '@nestjs/common';
import { JwtModule } from '@nestjs/jwt';
import { ConfigService } from '@nestjs/config';
import { RealtimeGateway } from './realtime.gateway';
import { MessagesModule } from '../messages/messages.module';
import { DatabaseModule } from '../database/database.module';
@Module({ imports: [DatabaseModule, MessagesModule, JwtModule.registerAsync({ inject: [ConfigService], useFactory: (c: ConfigService) => ({ secret: c.get('jwt.accessSecret') }) })], providers: [RealtimeGateway], exports: [RealtimeGateway] })
export class RealtimeModule {}
