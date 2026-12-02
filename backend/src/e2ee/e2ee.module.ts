import { Module } from '@nestjs/common';
import { JwtModule } from '@nestjs/jwt';
import { ConfigService } from '@nestjs/config';
import { E2eeService } from './e2ee.service';
import { E2eeController } from './e2ee.controller';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';

/** E2EE module (Phase 9–10): public key-bundle distribution only. */
@Module({
  imports: [
    JwtModule.registerAsync({
      inject: [ConfigService],
      useFactory: (c: ConfigService) => ({ secret: c.get('jwt.accessSecret') }),
    }),
  ],
  controllers: [E2eeController],
  providers: [E2eeService, JwtAuthGuard],
  exports: [E2eeService],
})
export class E2eeModule {}
