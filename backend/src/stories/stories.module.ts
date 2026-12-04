import { Module } from '@nestjs/common';
import { JwtModule } from '@nestjs/jwt';
import { ConfigService } from '@nestjs/config';
import { StoriesService } from './stories.service';
import { StoriesController } from './stories.controller';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';
import { DatabaseModule } from '../database/database.module';
import { MediaModule } from '../media/media.module';

@Module({
  imports: [
    DatabaseModule,
    MediaModule,
    JwtModule.registerAsync({ inject: [ConfigService], useFactory: (c: ConfigService) => ({ secret: c.get('jwt.accessSecret') }) }),
  ],
  controllers: [StoriesController],
  providers: [StoriesService, JwtAuthGuard],
  exports: [StoriesService],
})
export class StoriesModule {}
