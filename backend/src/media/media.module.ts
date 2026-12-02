import { Module } from '@nestjs/common';
import { JwtModule } from '@nestjs/jwt';
import { ConfigService } from '@nestjs/config';
import { MediaService } from './media.service';
import { MediaController } from './media.controller';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';
import { DatabaseModule } from '../database/database.module';
@Module({ imports: [DatabaseModule, JwtModule.registerAsync({ inject: [ConfigService], useFactory: (c: ConfigService) => ({ secret: c.get('jwt.accessSecret') }) })], controllers: [MediaController], providers: [MediaService, JwtAuthGuard], exports: [MediaService] })
export class MediaModule {}
