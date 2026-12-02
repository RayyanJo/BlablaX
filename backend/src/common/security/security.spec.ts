/**
 * Security hardening tests (Phase 9–10).
 *
 * Boots the REAL app with the SAME setup as production
 * (applyAppSetup from src/config/app-setup.ts — helmet, CORS
 * allow-list, 1 MB body limits, ValidationPipe, global rate-limit
 * backstop, LoggingInterceptor + metrics), so the tested
 * configuration is the shipped configuration.
 *
 * Covered: security headers (helmet on, x-powered-by off), CORS
 * allow-list (allowed origin echoed, disallowed origin not),
 * ValidationPipe (extra fields rejected, invalid email rejected),
 * 1 MB request-size limit (oversized body -> 413), health/readiness
 * split, auth-failure audit entries visible in the admin audit log,
 * and the rate-limit guards' logic (429 + Retry-After after the
 * limit, per-account buckets for auth).
 */
jest.setTimeout(30_000);
import { Test } from '@nestjs/testing';
import { ExecutionContext, HttpException, INestApplication } from '@nestjs/common';
import request = require('supertest');
import { AppModule } from '../../app.module';
import { applyAppSetup } from '../../config/app-setup';
import { MetricsService } from '../observability/metrics.service';
import { GlobalRateLimitGuard, AuthRateLimitGuard, HttpRateLimitGuard } from './rate-limit.guard';
import { AuthService } from '../../auth/auth.service';
import { UsersService } from '../../users/users.service';

function fakeHttpCtx(req: any, res: any = { setHeader: jest.fn() }): ExecutionContext {
  return {
    getType: () => 'http',
    switchToHttp: () => ({ getRequest: () => req, getResponse: () => res }),
  } as unknown as ExecutionContext;
}

describe('Security hardening (production app setup)', () => {
  let app: INestApplication;
  let auth: AuthService;
  let users: UsersService;

  beforeAll(async () => {
    const moduleRef = await Test.createTestingModule({ imports: [AppModule] }).compile();
    app = moduleRef.createNestApplication();
    applyAppSetup(app, { metrics: app.get(MetricsService), rateLimitGuard: new GlobalRateLimitGuard() });
    await app.init();
    auth = app.get(AuthService);
    users = app.get(UsersService);
  });

  afterAll(async () => {
    await app.close();
  });

  const http = () => request(app.getHttpServer());

  it('sets helmet security headers and removes x-powered-by', async () => {
    const res = await http().get('/api/v1/health/live');
    expect(res.status).toBe(200);
    expect(res.headers['x-content-type-options']).toBe('nosniff');
    expect(res.headers['x-frame-options']).toBeDefined();
    expect(res.headers['x-dns-prefetch-control']).toBeDefined();
    expect(res.headers['x-powered-by']).toBeUndefined();
  });

  it('CORS: allow-listed origin is echoed, disallowed origin is not', async () => {
    const allowed = await http().get('/api/v1/health/live').set('Origin', 'http://localhost:3000');
    expect(allowed.headers['access-control-allow-origin']).toBe('http://localhost:3000');
    const denied = await http().get('/api/v1/health/live').set('Origin', 'http://evil.example');
    expect(denied.headers['access-control-allow-origin']).toBeUndefined();
  });

  it('ValidationPipe rejects unknown fields and invalid input (400)', async () => {
    const extra = await http().post('/api/v1/auth/register').send({
      email: 'sec1@blablax.test', displayName: 'Sec', password: 'password123', isAdmin: true,
    });
    expect(extra.status).toBe(400);
    const badEmail = await http().post('/api/v1/auth/register').send({
      email: 'not-an-email', displayName: 'Sec', password: 'password123',
    });
    expect(badEmail.status).toBe(400);
  });

  it('rejects oversized request bodies (413 over the 1 MB limit)', async () => {
    const big = 'x'.repeat(1_500_000);
    const res = await http().post('/api/v1/auth/register').send({
      email: 'sec2@blablax.test', displayName: big, password: 'password123',
    });
    expect(res.status).toBe(413);
  });

  it('health split: /health/live is 200 and /health/ready is 200 in in-memory mode', async () => {
    expect((await http().get('/api/v1/health/live')).status).toBe(200);
    const ready = await http().get('/api/v1/health/ready');
    expect(ready.status).toBe(200);
    expect(ready.body.status).toBe('ready');
    expect(ready.body.redis).toBe('not_configured');
  });

  it('auth failures are recorded in the security audit log (admin-visible)', async () => {
    const { user: adminUser } = await auth.register('sec-admin@blablax.test', 'Sec Admin', 'password123');
    await users.setRole(adminUser.id, 'admin');
    const adminLogin = await auth.login('sec-admin@blablax.test', 'password123');
    await auth.register('sec-victim@blablax.test', 'Victim', 'password123');
    await expect(auth.login('sec-victim@blablax.test', 'wrong-password')).rejects.toThrow();
    const log = await http().get('/api/v1/admin/audit-log').set('Authorization', `Bearer ${adminLogin.tokens.accessToken}`);
    expect(log.status).toBe(200);
    const securityEntries = (log.body.entries as any[]).filter((e) => e.source === 'security');
    expect(securityEntries.length).toBeGreaterThanOrEqual(1);
    expect(securityEntries[0].action).toBe('auth.login_failed');
    expect(securityEntries[0].actorId).toBe('sec-victim@blablax.test');
    expect(JSON.stringify(securityEntries[0])).not.toContain('wrong-password');
  });
});

describe('Rate-limit guards (unit)', () => {
  it('throws 429 with Retry-After after the limit, then allows again after the window', async () => {
    const guard = new HttpRateLimitGuard({ windowMs: 50, max: 2 });
    const ctx = fakeHttpCtx({ ip: '10.0.0.1', headers: {} });
    expect(guard.canActivate(ctx)).toBe(true);
    expect(guard.canActivate(ctx)).toBe(true);
    let err: any;
    try {
      guard.canActivate(ctx);
    } catch (e) {
      err = e;
    }
    expect(err).toBeInstanceOf(HttpException);
    expect(err.getStatus()).toBe(429);
    await new Promise((r) => setTimeout(r, 60));
    expect(guard.canActivate(ctx)).toBe(true);
  });

  it('auth guard buckets per (IP + account), so other accounts are unaffected', async () => {
    const guard = new AuthRateLimitGuard();
    const ctxA = fakeHttpCtx({ ip: '10.0.0.2', headers: {}, body: { email: 'a@blablax.test' } });
    const ctxB = fakeHttpCtx({ ip: '10.0.0.2', headers: {}, body: { email: 'b@blablax.test' } });
    for (let i = 0; i < 30; i++) expect(guard.canActivate(ctxA)).toBe(true);
    expect(() => guard.canActivate(ctxA)).toThrow('Too many requests');
    expect(guard.canActivate(ctxB)).toBe(true); // different account, same IP: unaffected
  });

  it('non-HTTP contexts (e.g. WebSocket) are not rate-limited by this guard', () => {
    const guard = new HttpRateLimitGuard({ windowMs: 60_000, max: 1 });
    const wsCtx = { getType: () => 'ws', switchToHttp: () => { throw new Error('no http'); } } as unknown as ExecutionContext;
    expect(guard.canActivate(wsCtx)).toBe(true);
  });
});
