/**
 * QR add-friend endpoints over real HTTP (Phase: QR round).
 *
 * Boots the real AppModule with in-memory repositories and exercises
 * the actual routes + guards + ValidationPipe, so the status codes the
 * app will answer with are proven, not just the service return values:
 *   GET  /api/v1/users/:id/public — 200 with the safe shape, 404 unknown
 *   POST /api/v1/conversations/dm — 201 first call, 200 second call,
 *     400 self-DM / non-UUID, 404 unknown user
 */
import { closeTestApp, createTestApp, http, registerUser, TestApp } from '../test-utils';

describe('QR endpoints (HTTP)', () => {
  let t: TestApp;
  let a: { userId: string; email: string; token: string };
  let b: { userId: string; email: string; token: string };

  beforeAll(async () => {
    t = await createTestApp();
    a = await registerUser(t, 'qr-a@x.test', 'QR A');
    b = await registerUser(t, 'qr-b@x.test', 'QR B');
    await t.users.updateProfile(b.userId, { bio: 'QR friend', avatarUrl: 'https://cdn.example/qr-b.png' });
  });

  afterAll(async () => { await closeTestApp(t); });

  it('GET /users/:id/public returns only the safe fields, never email', async () => {
    const res = await http(t).get(`/api/v1/users/${b.userId}/public`).set('Authorization', `Bearer ${a.token}`);
    expect(res.status).toBe(200);
    expect(res.body).toEqual({ id: b.userId, displayName: 'QR B', bio: 'QR friend', avatarUrl: 'https://cdn.example/qr-b.png' });
    expect(res.body).not.toHaveProperty('email');
  });

  it('GET /users/:id/public omits bio/avatarUrl when unset and 404s unknown ids', async () => {
    const bare = await http(t).get(`/api/v1/users/${a.userId}/public`).set('Authorization', `Bearer ${a.token}`);
    expect(bare.status).toBe(200);
    expect(bare.body).toEqual({ id: a.userId, displayName: 'QR A' });
    const missing = await http(t).get('/api/v1/users/019a1f2e-0000-7000-8000-000000000099/public').set('Authorization', `Bearer ${a.token}`);
    expect(missing.status).toBe(404);
  });

  it('POST /conversations/dm is 201 first, 200 with the same id second', async () => {
    const first = await http(t).post('/api/v1/conversations/dm').set('Authorization', `Bearer ${a.token}`).send({ userId: b.userId });
    expect(first.status).toBe(201);
    expect(first.body.type).toBe('dm');
    expect(first.body.participants.map((p: { userId: string }) => p.userId).sort()).toEqual([a.userId, b.userId].sort());
    const second = await http(t).post('/api/v1/conversations/dm').set('Authorization', `Bearer ${a.token}`).send({ userId: b.userId });
    expect(second.status).toBe(200);
    expect(second.body.id).toBe(first.body.id);
  });

  it('POST /conversations/dm rejects self-DM, non-UUID and unknown users', async () => {
    const self = await http(t).post('/api/v1/conversations/dm').set('Authorization', `Bearer ${a.token}`).send({ userId: a.userId });
    expect(self.status).toBe(400);
    const bad = await http(t).post('/api/v1/conversations/dm').set('Authorization', `Bearer ${a.token}`).send({ userId: 'not-a-uuid' });
    expect(bad.status).toBe(400);
    const missing = await http(t).post('/api/v1/conversations/dm').set('Authorization', `Bearer ${a.token}`).send({ userId: '019a1f2e-0000-7000-8000-000000000099' });
    expect(missing.status).toBe(404);
  });

  it('both endpoints require auth', async () => {
    expect((await http(t).get(`/api/v1/users/${b.userId}/public`)).status).toBe(401);
    expect((await http(t).post('/api/v1/conversations/dm').send({ userId: b.userId })).status).toBe(401);
  });
});
