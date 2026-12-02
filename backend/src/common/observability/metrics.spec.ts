/**
 * Observability tests (Phase 9–10).
 *
 * Covered: MetricsService counters (unit), GET /admin/metrics is
 * admin-guarded (401 unauthenticated, 403 non-admin, 200 admin with
 * the counter shape), and messagesSent increments when a message is
 * sent through the API.
 */
import { MetricsService } from './metrics.service';
import { closeTestApp, createTestApp, http, registerUser, registerWithRole, TestApp } from '../../test-utils';

describe('MetricsService (unit)', () => {
  it('counts requests by status, errors, messages and AI calls', () => {
    const m = new MetricsService();
    m.recordRequest(200);
    m.recordRequest(200);
    m.recordRequest(404);
    m.recordRequest(500);
    m.recordMessageSent();
    m.recordMessageSent();
    m.recordAiCall();
    const s = m.snapshot();
    expect(s.requestsTotal).toBe(4);
    expect(s.requestsByStatus).toEqual({ '200': 2, '404': 1, '500': 1 });
    expect(s.errorsTotal).toBe(2);
    expect(s.messagesSent).toBe(2);
    expect(s.aiCalls).toBe(1);
    expect(s.uptimeSeconds).toBeGreaterThanOrEqual(0);
    expect(s.startedAt).toBeTruthy();
  });

  it('never throws from record methods', () => {
    const m = new MetricsService();
    expect(() => { m.recordRequest(NaN as any); m.recordMessageSent(); m.recordAiCall(); }).not.toThrow();
  });
});

describe('GET /admin/metrics (HTTP)', () => {
  let t: TestApp;
  let admin: { token: string };
  let user: { userId: string; token: string };

  beforeAll(async () => {
    t = await createTestApp();
    admin = await registerWithRole(t, 'metrics-admin@blablax.test', 'admin');
    user = await registerUser(t, 'metrics-user@blablax.test');
  });

  afterAll(async () => closeTestApp(t));

  it('is admin-guarded: 401 without a token, 403 for a non-admin', async () => {
    expect((await http(t).get('/api/v1/admin/metrics')).status).toBe(401);
    expect((await http(t).get('/api/v1/admin/metrics').set('Authorization', `Bearer ${user.token}`)).status).toBe(403);
  });

  it('returns the counter snapshot for an admin, and messagesSent grows when a message is sent', async () => {
    const before = await http(t).get('/api/v1/admin/metrics').set('Authorization', `Bearer ${admin.token}`);
    expect(before.status).toBe(200);
    expect(before.body).toHaveProperty('requestsTotal');
    expect(before.body).toHaveProperty('messagesSent');
    expect(before.body).toHaveProperty('aiCalls');
    expect(before.body).toHaveProperty('errorsTotal');
    const conv = await http(t).post('/api/v1/conversations').set('Authorization', `Bearer ${user.token}`).send({ type: 'dm', participantIds: [] });
    expect(conv.status).toBe(201);
    const sent = await http(t).post(`/api/v1/conversations/${conv.body.id}/messages`).set('Authorization', `Bearer ${user.token}`).send({ type: 'text', content: 'metrics probe' });
    expect(sent.status).toBe(201);
    const after = await http(t).get('/api/v1/admin/metrics').set('Authorization', `Bearer ${admin.token}`);
    expect(after.body.messagesSent).toBeGreaterThan(before.body.messagesSent);
  });
});
