/**
 * BlablaX — AI Gateway: real auth guard (Phase 5–8).
 *
 * Replaces `auth-placeholder.guard.ts` (deleted): the AI routes now use
 * the real `JwtAuthGuard` (JWT verification) plus plan enrichment.
 *
 * The JWT issued by AuthService carries `{ sub, email, role }` — there
 * is no `id` and no `plan` in the token. This guard therefore:
 *   1. verifies the token via JwtAuthGuard (401 when missing/invalid),
 *   2. maps `sub` → user `id`,
 *   3. loads the user's stored plan from the users repository (via
 *      PlanService; 'free' when the user has no plan / no longer exists),
 *   4. attaches `req.user = { id, email, role, plan }` for the controller
 *      and the gateway's quota checks.
 *
 * The plan is loaded per request so a plan change takes effect without
 * re-issuing tokens. The token's `role` is still authoritative for
 * role checks (RolesGuard reads `req.user.role`).
 *
 * Implementation note: this guard composes JwtAuthGuard rather than
 * extending it, because JwtAuthGuard declares a synchronous
 * `canActivate(): boolean` signature while plan loading is async.
 */
import { CanActivate, ExecutionContext, Injectable } from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import { ConfigService } from '@nestjs/config';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';
import { PlanService } from '../subscriptions/plan.service';

export interface AiRequestUser {
  id: string;
  email?: string;
  role?: string;
  plan: string;
}

@Injectable()
export class AiAuthGuard implements CanActivate {
  private readonly jwtGuard: JwtAuthGuard;

  constructor(jwt: JwtService, config: ConfigService, private readonly plans: PlanService) {
    this.jwtGuard = new JwtAuthGuard(jwt, config);
  }

  async canActivate(context: ExecutionContext): Promise<boolean> {
    this.jwtGuard.canActivate(context); // throws 401 when the token is missing/invalid
    const req = context.switchToHttp().getRequest();
    const payload = req.user as { sub: string; email?: string; role?: string };
    const plan = await this.plans.getPlanForUser(payload.sub);
    // Normalised shape for AI handlers: `id` (from JWT `sub`) + plan.
    req.user = { id: payload.sub, email: payload.email, role: payload.role, plan } as AiRequestUser;
    return true;
  }
}
