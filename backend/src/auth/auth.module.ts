import { Module } from '@nestjs/common';
import { JwtModule } from '@nestjs/jwt';
import { ConfigService } from '@nestjs/config';
import { AuthService } from './auth.service';
import { AuthController } from './auth.controller';
import { TwoFactorService } from './two-factor.service';
import { UsersModule } from '../users/users.module';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';
import { DatabaseModule } from '../database/database.module';
import { SecurityModule } from '../common/security/security.module';
@Module({ imports: [DatabaseModule, UsersModule, SecurityModule, JwtModule.registerAsync({ inject: [ConfigService], useFactory: (c: ConfigService) => ({ secret: c.get('jwt.accessSecret') }) })], controllers: [AuthController], providers: [AuthService, TwoFactorService, JwtAuthGuard], exports: [AuthService, TwoFactorService, JwtAuthGuard] })
export class AuthModule {}
