/**
 * BlablaX — HTTP rate limiting (Phase 9–10).
 *
 * In-memory sliding-window limiter (per process). Pure logic, no I/O,
 * no Redis: on a multi-instance deployment this limits per instance
 * only — the same documented limitation as the AI token-bucket limiter
 * (src/ai/rate-limit.ts). Production MUST back this with Redis (same
 * interface shape: key -> timestamps) before horizontal scaling.
 *
 * Limits (defaults, all per 60 s window):
 *   - GlobalRateLimitGuard: 600 requests / IP — applied globally in
 *     main.ts. Generous: it is a backstop against accidental floods,
 *     not the per-endpoint control.
 *   - AuthRateLimitGuard: 30 requests / (IP + account identifier) —
 *     on AuthController (register/login/refresh/2FA). Keyed by the
 *     account identifier when the body carries one, so one abusive
 *     account cannot exhaust the bucket for every other IP, and one IP
 *     cannot brute-force many accounts without hitting its own buckets.
 *   - AiRateLimitGuard: 60 requests / authenticated user (else IP) —
 *     on AiController, in addition to the gateway's per-model token
 *     bucket and plan quota.
 *
 * Behaviour: exceeding the limit throws 429 with a `Retry-After`
 * header (seconds until the oldest entry leaves the window). The guard
 * returns `true` for non-HTTP contexts (WebSocket, RPC) — realtime
 * traffic is not HTTP-rate-limited by this guard.
 */
import {
  CanActivate,
  ExecutionContext,
  HttpException,
  HttpStatus,
  Injectable,
} from '@nestjs/common';

export interface RateLimitOptions {
  windowMs: number;
  max: number;
  /** Key for the bucket. Defaults to the client IP. */
  key?: (req: any) => string;
}

function clientIp(req: any): string {
  const forwarded = req.headers?.['x-forwarded-for'];
  if (typeof forwarded === 'string' && forwarded) return forwarded.split(',')[0].trim();
  return req.ip || req.connection?.remoteAddress || 'unknown';
}

@Injectable()
export class HttpRateLimitGuard implements CanActivate {
  private readonly hits = new Map<string, number[]>();

  constructor(private readonly opts: RateLimitOptions) {}

  canActivate(ctx: ExecutionContext): boolean {
    if (ctx.getType() !== 'http') return true;
    const req = ctx.switchToHttp().getRequest();
    const res = ctx.switchToHttp().getResponse();
    const key = this.opts.key ? this.opts.key(req) : clientIp(req);
    const now = Date.now();
    const windowStart = now - this.opts.windowMs;
    const stamps = (this.hits.get(key) || []).filter((t) => t > windowStart);
    if (stamps.length >= this.opts.max) {
      const retryAfterSec = Math.max(
        1,
        Math.ceil((stamps[0] + this.opts.windowMs - now) / 1000),
      );
      if (res?.setHeader) res.setHeader('Retry-After', String(retryAfterSec));
      throw new HttpException(
        { message: 'Too many requests', retryAfterSeconds: retryAfterSec },
        HttpStatus.TOO_MANY_REQUESTS,
      );
    }
    stamps.push(now);
    this.hits.set(key, stamps);
    return true;
  }
}

@Injectable()
export class GlobalRateLimitGuard extends HttpRateLimitGuard {
  constructor() {
    super({ windowMs: 60_000, max: 600 });
  }
}

@Injectable()
export class AuthRateLimitGuard extends HttpRateLimitGuard {
  constructor() {
    super({
      windowMs: 60_000,
      max: 30,
      key: (req: any) => {
        const id =
          req.body?.email || req.body?.refreshToken?.slice?.(0, 8) || '';
        return `auth:${clientIp(req)}:${id}`;
      },
    });
  }
}

@Injectable()
export class AiRateLimitGuard extends HttpRateLimitGuard {
  constructor() {
    super({
      windowMs: 60_000,
      max: 60,
      key: (req: any) => `ai:${req.user?.sub || req.user?.id || clientIp(req)}`,
    });
  }
}
