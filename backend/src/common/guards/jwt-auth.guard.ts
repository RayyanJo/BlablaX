import { CanActivate, ExecutionContext, Injectable, UnauthorizedException } from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import { ConfigService } from '@nestjs/config';
/** Minimal JWT guard (no Passport strategy in Phase 1 — JwtService verification is explicit and testable). */
@Injectable()
export class JwtAuthGuard implements CanActivate {
  constructor(private readonly jwt: JwtService, private readonly config: ConfigService) {}
  canActivate(ctx: ExecutionContext): boolean {
    const req = ctx.switchToHttp().getRequest();
    const header = req.headers?.authorization || '';
    const token = header.startsWith('Bearer ') ? header.slice(7) : '';
    if (!token) throw new UnauthorizedException('Missing access token');
    try {
      req.user = this.jwt.verify(token, { secret: this.config.get('jwt.accessSecret') });
      return true;
    } catch { throw new UnauthorizedException('Invalid or expired access token'); }
  }
}
