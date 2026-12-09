/**
 * Fix round 3 — regression coverage for the live-confirmed logout bug
 * reported by Instinct (2026-12-09): POST /auth/logout with NO body
 * returned 400. The refresh token must be optional: a body-less logout
 * returns 201 {ok: true}, and when the caller presents a valid access
 * token (or a refresh token) the corresponding session is revoked
 * best-effort — logout stays idempotent and never 400s on a missing
 * or already-invalid token.
 *
 * Written fail-first: the no-body test failed with 400 on the old code
 * and passes after the fix.
 */
import { closeTestApp, createTestApp, http, TestApp } from '../test-utils';

describe('Fix round 3 — POST /auth/logout without a body', () => {
  let t: TestApp;
  beforeAll(async () => { t = await createTestApp(); });
  afterAll(async () => { await closeTestApp(t); });

  async function freshLogin() {
    const email = `r3-logout-${Date.now()}-${Math.random().toString(36).slice(2, 8)}@blablax.test`;
    const { tokens } = await t.auth.register(email, 'Logout User', 'password123');
    return { email, tokens };
  }

  it('logout with NO body and NO auth header → 201 {ok: true}', async () => {
    await freshLogin();
    const res = await http(t).post('/api/v1/auth/logout').expect(201);
    expect(res.body.ok).toBe(true);
  });

  it('logout with NO body but a valid access token → 201 and the session is revoked (refresh then 401s)', async () => {
    const { tokens } = await freshLogin();
    await http(t)
      .post('/api/v1/auth/logout')
      .set('Authorization', `Bearer ${tokens.accessToken}`)
      .expect(201);
    await http(t)
      .post('/api/v1/auth/refresh')
      .send({ refreshToken: tokens.refreshToken })
      .expect(401);
  });

  it('logout WITH a refresh token → 201 and the session is revoked (refresh then 401s)', async () => {
    const { tokens } = await freshLogin();
    const res = await http(t)
      .post('/api/v1/auth/logout')
      .send({ refreshToken: tokens.refreshToken })
      .expect(201);
    expect(res.body.ok).toBe(true);
    await http(t)
      .post('/api/v1/auth/refresh')
      .send({ refreshToken: tokens.refreshToken })
      .expect(401);
  });

  it('logout with a garbage refresh token → 201 (idempotent, never 400/500)', async () => {
    await freshLogin();
    await http(t)
      .post('/api/v1/auth/logout')
      .send({ refreshToken: 'not-a-real-token' })
      .expect(201);
  });

  it('logout with NO body twice in a row → 201 both times', async () => {
    const { tokens } = await freshLogin();
    await http(t)
      .post('/api/v1/auth/logout')
      .set('Authorization', `Bearer ${tokens.accessToken}`)
      .expect(201);
    await http(t).post('/api/v1/auth/logout').expect(201);
  });
});
