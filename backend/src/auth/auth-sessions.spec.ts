/**
 * Reliability round — item 11 (session limit, 5 max).
 *
 * Fail-first: pins the agreed contract with the mobile sessions screen —
 *   - GET /auth/sessions → 200 [{id, createdAt, lastUsedAt, current, userAgent, ip}]
 *   - DELETE /auth/sessions/:id → 200 {ok: true} for another session;
 *     deleting the CURRENT session → 400; unknown / foreign id → 404
 *   - a 6th login evicts the OLDEST session automatically
 *   - refresh rotates (single-use) without growing the session list
 *   - a revoked session's refresh token no longer refreshes (re-login needed)
 *   - userAgent / ip captured at login are listed
 */
import { Test } from '@nestjs/testing';
import { ConfigModule } from '@nestjs/config';
import { JwtModule } from '@nestjs/jwt';
import configuration from '../config/configuration';
import { AuthService, TokenPair } from './auth.service';
import { UserRecord } from '../users/users.service';
import { TwoFactorService } from './two-factor.service';
import { UsersModule } from '../users/users.module';
import { SESSION_REPOSITORY } from '../database/repositories';
import { InMemorySessionRepository } from '../database/in-memory-repositories';
import { closeTestApp, createTestApp, http, registerUser, TestApp } from '../test-utils';

describe('AuthService — session limit (reliability item 11)', () => {
  let svc: AuthService;

  beforeEach(async () => {
    const m = await Test.createTestingModule({
      imports: [ConfigModule.forRoot({ isGlobal: true, load: [configuration] }), JwtModule.register({}), UsersModule],
      providers: [AuthService, TwoFactorService, { provide: SESSION_REPOSITORY, useValue: new InMemorySessionRepository() }],
    }).compile();
    svc = m.get(AuthService);
  });

  it('a 6th login evicts the oldest session (max 5)', async () => {
    const { user } = await svc.register('s1@blablax.test', 'S1', 'password123');
    const registrationSessionId = (await svc.listSessions(user.id))[0].id;
    const logins: Array<{ user: UserRecord; tokens: TokenPair }> = [];
    for (let i = 0; i < 6; i++) {
      logins.push(await svc.login('s1@blablax.test', 'password123', `device-${i}`));
    }
    const sessions = await svc.listSessions(user.id);
    expect(sessions).toHaveLength(5);
    const ids = sessions.map((s) => s.id);
    // The two oldest sessions (registration + first login) were evicted.
    expect(ids).not.toContain(registrationSessionId);
    await expect(svc.refresh(logins[0].tokens.refreshToken)).rejects.toThrow();
    // The 5 surviving sessions still refresh.
    await expect(svc.refresh(logins[5].tokens.refreshToken)).resolves.toBeTruthy();
  });

  it('listSessions returns the agreed shape (no refresh token hash)', async () => {
    const { user } = await svc.register('s2@blablax.test', 'S2', 'password123');
    await svc.login('s2@blablax.test', 'password123', 'phone', {
      userAgent: 'BlablaX-Test/1.0',
      ip: '203.0.113.7',
    });
    const sessions = await svc.listSessions(user.id);
    expect(sessions).toHaveLength(2); // registration + login
    for (const s of sessions) {
      expect(Object.keys(s).sort()).toEqual(
        ['createdAt', 'current', 'id', 'ip', 'lastUsedAt', 'userAgent'].sort(),
      );
      expect(s).not.toHaveProperty('refreshTokenHash');
      expect(s.createdAt).toBeInstanceOf(Date);
      expect(s.lastUsedAt).toBeInstanceOf(Date);
      expect(typeof s.current).toBe('boolean');
    }
    const loginSession = sessions.find((s) => s.userAgent === 'BlablaX-Test/1.0');
    expect(loginSession).toBeDefined();
    expect(loginSession!.ip).toBe('203.0.113.7');
  });

  it('listSessions marks exactly the given session as current', async () => {
    const { user } = await svc.register('s3@blablax.test', 'S3', 'password123');
    await svc.login('s3@blablax.test', 'password123', 'phone');
    const sessions = await svc.listSessions(user.id);
    expect(sessions).toHaveLength(2);
    const marked = await svc.listSessions(user.id, sessions[1].id);
    expect(marked.filter((s) => s.current)).toHaveLength(1);
    expect(marked.find((s) => s.current)!.id).toBe(sessions[1].id);
    // No current id given → nothing is marked current.
    expect((await svc.listSessions(user.id)).every((s) => s.current === false)).toBe(true);
  });

  it('deleteSession revokes another session; its refresh token then fails', async () => {
    const { user } = await svc.register('s4@blablax.test', 'S4', 'password123');
    const login = await svc.login('s4@blablax.test', 'password123', 'phone');
    const sessions = await svc.listSessions(user.id);
    expect(sessions).toHaveLength(2);
    const other = sessions.find((s) => s.id !== sessions[0].id)!;
    // Revoke the login session while "current" is the registration one.
    expect(await svc.deleteSession(user.id, other.id, sessions[0].id)).toBe(true);
    await expect(svc.refresh(login.tokens.refreshToken)).rejects.toThrow();
    expect(await svc.listSessions(user.id)).toHaveLength(1);
  });

  it('deleteSession refuses the current session (400) and unknown/foreign ids (404)', async () => {
    const { user } = await svc.register('s5@blablax.test', 'S5', 'password123');
    const login = await svc.login('s5@blablax.test', 'password123', 'phone');
    const sessions = await svc.listSessions(user.id);
    const current = sessions[1].id;
    await expect(svc.deleteSession(user.id, current, current)).rejects.toThrow(/current session/i);
    await expect(
      svc.deleteSession(user.id, '55555555-5555-4555-8555-555555555555', current),
    ).rejects.toThrow(/not found/i);
    // A session of another user cannot be deleted either.
    const { user: other } = await svc.register('s5b@blablax.test', 'S5b', 'password123');
    await expect(svc.deleteSession(other.id, sessions[0].id, undefined)).rejects.toThrow(/not found/i);
    // The login still works — nothing was revoked by the refused deletes.
    await expect(svc.refresh(login.tokens.refreshToken)).resolves.toBeTruthy();
  });

  it('refresh rotates without growing the list past 5', async () => {
    const { user } = await svc.register('s6@blablax.test', 'S6', 'password123');
    let tokens = (await svc.login('s6@blablax.test', 'password123')).tokens;
    for (let i = 0; i < 4; i++) tokens = (await svc.refresh(tokens.refreshToken));
    expect(await svc.listSessions(user.id)).toHaveLength(2); // register + rotated login
    tokens = (await svc.refresh(tokens.refreshToken));
    expect(await svc.listSessions(user.id)).toHaveLength(2);
  });
});

describe('AuthController — sessions endpoints (reliability item 11)', () => {
  let t: TestApp;
  beforeEach(async () => { t = await createTestApp(); });
  afterEach(async () => { await closeTestApp(t); });

  it('GET lists sessions with `current`; DELETE revokes another, refuses current, 404s unknown', async () => {
    const u = await registerUser(t, 'http-s1@blablax.test');
    // Second login from a distinct client (User-Agent header captured).
    const login2 = await http(t)
      .post('/api/v1/auth/login')
      .set('User-Agent', 'BlablaX-Test/1.0')
      .send({ email: 'http-s1@blablax.test', password: 'password123' })
      .expect(201);
    const token2 = login2.body.tokens.accessToken as string;

    const listed = await http(t)
      .get('/api/v1/auth/sessions')
      .set('Authorization', `Bearer ${token2}`)
      .expect(200);
    expect(listed.body).toHaveLength(2);
    const current = listed.body.filter((s: any) => s.current);
    expect(current).toHaveLength(1);
    expect(current[0].userAgent).toBe('BlablaX-Test/1.0');
    expect(current[0]).toHaveProperty('lastUsedAt');
    expect(current[0]).not.toHaveProperty('refreshTokenHash');
    const other = listed.body.find((s: any) => !s.current);

    // Revoking the OTHER session works…
    await http(t)
      .delete(`/api/v1/auth/sessions/${other.id}`)
      .set('Authorization', `Bearer ${token2}`)
      .expect(200)
      .expect((res: any) => expect(res.body).toEqual({ ok: true }));
    const after = await http(t)
      .get('/api/v1/auth/sessions')
      .set('Authorization', `Bearer ${token2}`)
      .expect(200);
    expect(after.body).toHaveLength(1);

    // …revoking the CURRENT session is refused…
    await http(t)
      .delete(`/api/v1/auth/sessions/${current[0].id}`)
      .set('Authorization', `Bearer ${token2}`)
      .expect(400);

    // …and an unknown id 404s.
    await http(t)
      .delete('/api/v1/auth/sessions/66666666-6666-4666-8666-666666666666')
      .set('Authorization', `Bearer ${token2}`)
      .expect(404);
  });

  it('a 6th HTTP login evicts the oldest session', async () => {
    const u = await registerUser(t, 'http-s2@blablax.test');
    let lastToken = u.token;
    for (let i = 0; i < 5; i++) {
      const res = await http(t)
        .post('/api/v1/auth/login')
        .send({ email: 'http-s2@blablax.test', password: 'password123' })
        .expect(201);
      lastToken = res.body.tokens.accessToken;
    }
    const listed = await http(t)
      .get('/api/v1/auth/sessions')
      .set('Authorization', `Bearer ${lastToken}`)
      .expect(200);
    expect(listed.body).toHaveLength(5);
    expect(listed.body.filter((s: any) => s.current)).toHaveLength(1);
  });
});
