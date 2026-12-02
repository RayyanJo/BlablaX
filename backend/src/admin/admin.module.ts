import { Module } from '@nestjs/common';
import { JwtModule } from '@nestjs/jwt';
import { ConfigService } from '@nestjs/config';
import { AdminController } from './admin.controller';
import { AdminAuditService } from './audit.service';
import { UsersModule } from '../users/users.module';
import { AiModule } from '../ai/ai.module';
import { DatabaseModule } from '../database/database.module';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';
import { RolesGuard } from '../common/guards/roles.guard';
import { SecurityModule } from '../common/security/security.module';
@Module({
  imports: [
    UsersModule,
    AiModule,
    DatabaseModule,
    SecurityModule,
    JwtModule.registerAsync({ inject: [ConfigService], useFactory: (c: ConfigService) => ({ secret: c.get('jwt.accessSecret') }) }),
  ],
  controllers: [AdminController],
  providers: [JwtAuthGuard, RolesGuard, AdminAuditService],
})
export class AdminModule {}
