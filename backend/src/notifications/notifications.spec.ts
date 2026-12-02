/**
 * Notifications tests (Phase 9–10) — HTTP via the real app.
 *
 * Covered: device registration (token NEVER echoed, upsert on
 * re-register, platform/provider mismatch rejected), device
 * unregister, preferences get/update, notification list + mark-read,
 * and the honest push boundary: send-test returns 503
 * PUSH_NOT_CONFIGURED while no FCM/APNs credentials exist — no fake
 * send is ever claimed.
 */
import { closeTestApp, createTestApp, http, registerUser, TestApp } from '../test-utils';

describe('Notifications (in-app implemented; push delivery interface-only)', () => {
  let t: TestApp;
  let a: { userId: string; token: string };

  beforeAll(async () => {
    t = await createTestApp();
    a = await registerUser(t, 'notif-a@blablax.test');
  });

  afterAll(async () => closeTestApp(t));

  it('registers a device without ever echoing the push token', async () => {
    const res = await http(t)
      .post('/api/v1/notifications/devices')
      .set('Authorization', `Bearer ${a.token}`)
      .send({ device_id: 'dev-1', platform: 'ios', push_token: 'secret-apns-token-123', provider: 'apns' });
    expect(res.status).toBe(201);
    expect(res.body.device_id).toBe('dev-1');
    expect(res.body.platform).toBe('ios');
    expect(res.body.provider).toBe('apns');
    expect(JSON.stringify(res.body)).not.toContain('secret-apns-token-123');
    // Re-registering upserts (same device, new token) and still never echoes it.
    const res2 = await http(t)
      .post('/api/v1/notifications/devices')
      .set('Authorization', `Bearer ${a.token}`)
      .send({ device_id: 'dev-1', platform: 'ios', push_token: 'rotated-token-456', provider: 'apns' });
    expect(res2.status).toBe(201);
    expect(JSON.stringify(res2.body)).not.toContain('rotated-token-456');
  });

  it('rejects a platform/provider mismatch (ios must be apns) with 400', async () => {
    const res = await http(t)
      .post('/api/v1/notifications/devices')
      .set('Authorization', `Bearer ${a.token}`)
      .send({ device_id: 'dev-2', platform: 'ios', push_token: 'x', provider: 'fcm' });
    expect(res.status).toBe(400);
    expect(JSON.stringify(res.body)).toContain('does not match platform');
  });

  it('unregisters a device (204) and preferences round-trip', async () => {
    const prefs = await http(t).get('/api/v1/notifications/preferences').set('Authorization', `Bearer ${a.token}`);
    expect(prefs.status).toBe(200);
    expect(prefs.body.messages).toBe(true);
    expect(prefs.body.marketing).toBe(false);
    const updated = await http(t)
      .patch('/api/v1/notifications/preferences')
      .set('Authorization', `Bearer ${a.token}`)
      .send({ marketing: true, quiet_hours: { enabled: true, start: '23:00', end: '07:00', timezone: 'UTC' } });
    expect(updated.status).toBe(200);
    expect(updated.body.marketing).toBe(true);
    expect(updated.body.quiet_hours.enabled).toBe(true);
    expect(updated.body.messages).toBe(true); // untouched fields preserved
    const del = await http(t).delete('/api/v1/notifications/devices/dev-1').set('Authorization', `Bearer ${a.token}`);
    expect(del.status).toBe(204);
  });

  it('lists notifications (empty for a new user) and mark-read reports 0', async () => {
    const list = await http(t).get('/api/v1/notifications').set('Authorization', `Bearer ${a.token}`);
    expect(list.status).toBe(200);
    expect(list.body.data).toEqual([]);
    const read = await http(t).post('/api/v1/notifications/read').set('Authorization', `Bearer ${a.token}`).send({ mark_all: true });
    expect(read.status).toBe(201);
    expect(read.body.marked_read).toBe(0);
  });

  it('send-test refuses with 503 PUSH_NOT_CONFIGURED (no fake send)', async () => {
    await http(t)
      .post('/api/v1/notifications/devices')
      .set('Authorization', `Bearer ${a.token}`)
      .send({ device_id: 'dev-3', platform: 'android', push_token: 'fcm-token-xyz', provider: 'fcm' });
    const res = await http(t)
      .post('/api/v1/notifications/send-test')
      .set('Authorization', `Bearer ${a.token}`)
      .send({ title: 'Hello', body: 'test' });
    expect(res.status).toBe(503);
    expect(JSON.stringify(res.body)).toContain('PUSH_NOT_CONFIGURED');
  });

  it('unauthenticated callers get 401', async () => {
    expect((await http(t).get('/api/v1/notifications')).status).toBe(401);
  });
});
