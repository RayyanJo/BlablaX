/**
 * Admin RBAC spec (Phase 5–8).
 *
 * Every /admin/* route requires JWT auth + role admin/moderator.
 * Non-admin users get 403; unauthenticated requests get 401.
 * Admins can list/search users, ban/unban, set plans, resolve reports,
 * read AI usage totals, system health, and the (in-memory) audit log —
 * and each mutating action leaves an audit entry.
 */
import { closeTestApp, createTestApp, http, registerUser, registerWithRole, TestApp } from '../test-utils';

describe('AdminController RBAC', () => {
  let t: TestApp;
  beforeEach(async () => { t = await createTestApp(); });
  afterEach(async () => { await closeTestApp(t); });

  it('rejects unauthenticated requests (401) and non-admin users (403)', async () => {
    const user = await registerUser(t, 'plain-user@blablax.test');
    await http(t).get('/api/v1/admin/users').expect(401);
    await http(t).get('/api/v1/admin/users').set('Authorization', `Bearer ${user.token}`).expect(403);
    await http(t).post('/api/v1/admin/users/someone/ban').set('Authorization', `Bearer ${user.token}`).expect(403);
    await http(t).get('/api/v1/admin/audit-log').set('Authorization', `Bearer ${user.token}`).expect(403);
    await http(t).get('/api/v1/admin/health').set('Authorization', `Bearer ${user.token}`).expect(403);
  });

  it('lets admins list/search users, ban/unban, set plans, and see it in the audit log', async () => {
    const admin = await registerWithRole(t, 'admin@blablax.test', 'admin');
    const target = await registerUser(t, 'target@blablax.test', 'Target Person');

    const list = await http(t).get('/api/v1/admin/users').set('Authorization', `Bearer ${admin.token}`).expect(200);
    expect(list.body.some((u: any) => u.email === 'target@blablax.test')).toBe(true);
    // Password hashes are never exposed.
    expect(list.body.every((u: any) => !('passwordHash' in u))).toBe(true);

    const search = await http(t).get('/api/v1/admin/users?q=target@').set('Authorization', `Bearer ${admin.token}`).expect(200);
    expect(search.body).toHaveLength(1);
    expect(search.body[0].email).toBe('target@blablax.test');
    const searchNone = await http(t).get('/api/v1/admin/users?q=zzz-no-match').set('Authorization', `Bearer ${admin.token}`).expect(200);
    expect(searchNone.body).toHaveLength(0);

    const banned = await http(t).post(`/api/v1/admin/users/${target.userId}/ban`).set('Authorization', `Bearer ${admin.token}`).expect(201);
    expect(banned.body.banned).toBe(true);
    const unbanned = await http(t).post(`/api/v1/admin/users/${target.userId}/unban`).set('Authorization', `Bearer ${admin.token}`).expect(201);
    expect(unbanned.body.banned).toBe(false);

    const planned = await http(t)
      .post(`/api/v1/admin/users/${target.userId}/plan`)
      .set('Authorization', `Bearer ${admin.token}`)
      .send({ plan: 'pro' })
      .expect(201);
    expect(planned.body.plan).toBe('pro');
    await http(t)
      .post(`/api/v1/admin/users/${target.userId}/plan`)
      .set('Authorization', `Bearer ${admin.token}`)
      .send({ plan: 'diamond' })
      .expect(400);

    const audit = await http(t).get('/api/v1/admin/audit-log').set('Authorization', `Bearer ${admin.token}`).expect(200);
    const actions = audit.body.entries.map((e: any) => e.action);
    expect(actions).toContain('user.ban');
    expect(actions).toContain('user.unban');
    expect(actions).toContain('user.set_plan');
    expect(audit.body.storage).toMatch(/in-memory/);
  });

  it('lets admins resolve reports, read AI usage totals, stats, and system health', async () => {
    const admin = await registerWithRole(t, 'admin2@blablax.test', 'admin');
    const reporter = await registerUser(t, 'reporter@blablax.test');
    const target = await registerUser(t, 'reported@blablax.test');
    const report = await t.users.report(reporter.userId, target.userId, 'spam');

    const reports = await http(t).get('/api/v1/admin/reports').set('Authorization', `Bearer ${admin.token}`).expect(200);
    expect(reports.body.some((r: any) => r.id === report.id)).toBe(true);

    const resolved = await http(t)
      .post(`/api/v1/admin/reports/${report.id}/resolve`)
      .set('Authorization', `Bearer ${admin.token}`)
      .send({ status: 'actioned' })
      .expect(201);
    expect(resolved.body.status).toBe('actioned');

    const usage = await http(t).get('/api/v1/admin/ai/usage').set('Authorization', `Bearer ${admin.token}`).expect(200);
    expect(usage.body.usedTokensThisMonth).toBe(0);
    expect(Array.isArray(usage.body.entries)).toBe(true);

    const stats = await http(t).get('/api/v1/admin/stats').set('Authorization', `Bearer ${admin.token}`).expect(200);
    expect(stats.body.users).toBeGreaterThanOrEqual(3);
    expect(stats.body.openReports).toBe(0);

    // No DATABASE_URL / REDIS_URL in tests: health reports honestly.
    const health = await http(t).get('/api/v1/admin/health').set('Authorization', `Bearer ${admin.token}`).expect(200);
    expect(health.body.db).toBe('unreachable');
    expect(health.body.redis).toBe('not_configured');
  });

  it('lets moderators read admin routes too', async () => {
    const mod = await registerWithRole(t, 'mod@blablax.test', 'moderator');
    await http(t).get('/api/v1/admin/users').set('Authorization', `Bearer ${mod.token}`).expect(200);
  });
});
