/**
 * Notifications tests (Phase 9–10) — HTTP via the real app.
 *
 * Covered: device registration (token NEVER echoed, upsert on
 * re-register, platform/provider mismatch rejected), device
 * unregister, preferences get/update, notification list + mark-read,
 * and the honest push boundary: send-test returns 503
 * PUSH_NOT_CONFIGURED while no FCM/APNs credentials exist — no fake
 * send is ever claimed. With FCM_SERVICE_ACCOUNT_JSON set, FCM is
 * real (firebase-admin is mocked here — no live network): send-test
 * sends via the mock using the STORED (AES-256-GCM encrypted) token,
 * and the raw token is never echoed or stored in plaintext. APNs
 * stays interface-only (503).
 *
 * The firebase-admin mocks are module-wide in this file but only
 * touched when the env var is set; the unconfigured tests never
 * call them.
 */
import { getMessaging } from 'firebase-admin/messaging';

jest.mock('firebase-admin/app', () => {
  const apps: unknown[] = [];
  return {
    getApps: jest.fn(() => apps),
    initializeApp: jest.fn(() => {
      apps.push({});
      return {};
    }),
    cert: jest.fn((sa: unknown) => sa),
  };
});
jest.mock('firebase-admin/messaging', () => {
  // One shared `send` mock: getMessaging() returns a fresh wrapper
  // each call, but always the same `send` fn the provider uses.
  const sendMock = jest.fn(async () => 'mock-fcm-message-id');
  return { getMessaging: jest.fn(() => ({ send: sendMock })) };
});

// The mocked messaging client (same `send` fn the provider uses).
const mockSend = (getMessaging as unknown as jest.Mock)().send as jest.Mock;

import { closeTestApp, createTestApp, http, registerUser, TestApp } from '../test-utils';

// Deliberately fake service-account shape (never real credentials).
const FAKE_SA_JSON = JSON.stringify({
  project_id: 'fake-project',
  private_key: '-----BEGIN PRIVATE KEY-----\nfake\n-----END PRIVATE KEY-----\n',
  client_email: 'fake@fake-project.iam.gserviceaccount.com',
});

describe('Notifications (in-app implemented; push unconfigured → 503)', () => {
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

describe('Notifications — FCM configured (firebase-admin mocked, no live network)', () => {
  let t: TestApp;
  let a: { userId: string; token: string };

  beforeAll(async () => {
    process.env.FCM_SERVICE_ACCOUNT_JSON = FAKE_SA_JSON;
    t = await createTestApp();
    a = await registerUser(t, 'notif-fcm@blablax.test');
    await http(t)
      .post('/api/v1/notifications/devices')
      .set('Authorization', `Bearer ${a.token}`)
      .send({ device_id: 'dev-fcm-1', platform: 'android', push_token: 'raw-fcm-token-abc', provider: 'fcm' });
  });

  afterAll(async () => {
    await closeTestApp(t);
    delete process.env.FCM_SERVICE_ACCOUNT_JSON;
  });

  beforeEach(() => mockSend.mockClear());

  it('send-test without a token sends via the STORED (encrypted) token', async () => {
    // The device was registered with 'raw-fcm-token-abc' in beforeAll;
    // the token is stored AES-256-GCM encrypted, so send-test no
    // longer needs a transient token (the old 400 PUSH_TOKEN_REQUIRED
    // behaviour applied only while the backend stored just the hash).
    const res = await http(t)
      .post('/api/v1/notifications/send-test')
      .set('Authorization', `Bearer ${a.token}`)
      .send({ title: 'Hello', body: 'test' });
    expect(res.status).toBe(201);
    expect(res.body).toEqual({ attempted: 1, sent: 1 });
    expect(JSON.stringify(res.body)).not.toContain('raw-fcm-token-abc');
    expect(mockSend).toHaveBeenCalledTimes(1);
    const sent = mockSend.mock.calls[0][0] as Record<string, unknown>;
    expect(sent.token).toBe('raw-fcm-token-abc');
    expect(sent.notification).toEqual({ title: 'Hello', body: 'test' });
  });

  it('send-test with an explicit push_token overrides the stored token', async () => {
    const res = await http(t)
      .post('/api/v1/notifications/send-test')
      .set('Authorization', `Bearer ${a.token}`)
      .send({ title: 'Hello', body: 'test', push_token: 'other-token-xyz' });
    expect(res.status).toBe(201);
    expect(res.body).toEqual({ attempted: 1, sent: 1 });
    const sent = mockSend.mock.calls[0][0] as Record<string, unknown>;
    expect(sent.token).toBe('other-token-xyz');
  });

  it('FCM provider outage maps to 503 PUSH_DELIVERY_FAILED without leaking provider internals', async () => {
    mockSend.mockRejectedValueOnce(
      Object.assign(new Error('INTERNAL: request error — secret-detail'), { code: 'messaging/internal-error' }),
    );
    const res = await http(t)
      .post('/api/v1/notifications/send-test')
      .set('Authorization', `Bearer ${a.token}`)
      .send({ title: 'Hello', body: 'test', push_token: 'raw-fcm-token-abc' });
    expect(res.status).toBe(503);
    expect(JSON.stringify(res.body)).toContain('PUSH_DELIVERY_FAILED');
    expect(JSON.stringify(res.body)).not.toContain('secret-detail');
    expect(JSON.stringify(res.body)).not.toContain('messaging/internal-error');
  });

  it('invalid token maps to 400 PUSH_TOKEN_INVALID', async () => {
    mockSend.mockRejectedValueOnce(
      Object.assign(new Error('token not registered'), { code: 'messaging/registration-token-not-registered' }),
    );
    const res = await http(t)
      .post('/api/v1/notifications/send-test')
      .set('Authorization', `Bearer ${a.token}`)
      .send({ title: 'Hello', body: 'test', push_token: 'raw-fcm-token-abc' });
    expect(res.status).toBe(400);
    expect(JSON.stringify(res.body)).toContain('PUSH_TOKEN_INVALID');
  });
});

describe('Notifications — invalid FCM config stays unconfigured (503)', () => {
  let tBadJson: TestApp;
  let tokenBadJson: string;
  let tMissingFields: TestApp;
  let tokenMissingFields: string;

  beforeAll(async () => {
    process.env.FCM_SERVICE_ACCOUNT_JSON = 'not-json{';
    tBadJson = await createTestApp();
    const a = await registerUser(tBadJson, 'notif-bad-json@blablax.test');
    tokenBadJson = a.token;
    await http(tBadJson)
      .post('/api/v1/notifications/devices')
      .set('Authorization', `Bearer ${a.token}`)
      .send({ device_id: 'dev-bad', platform: 'android', push_token: 'tok', provider: 'fcm' });

    process.env.FCM_SERVICE_ACCOUNT_JSON = JSON.stringify({ project_id: 'only-project-id' });
    tMissingFields = await createTestApp();
    const b = await registerUser(tMissingFields, 'notif-missing-fields@blablax.test');
    tokenMissingFields = b.token;
    await http(tMissingFields)
      .post('/api/v1/notifications/devices')
      .set('Authorization', `Bearer ${b.token}`)
      .send({ device_id: 'dev-missing', platform: 'android', push_token: 'tok', provider: 'fcm' });
  });

  afterAll(async () => {
    await closeTestApp(tBadJson);
    await closeTestApp(tMissingFields);
    delete process.env.FCM_SERVICE_ACCOUNT_JSON;
  });

  it('malformed JSON keeps the app unconfigured (503 PUSH_NOT_CONFIGURED)', async () => {
    const res = await http(tBadJson)
      .post('/api/v1/notifications/send-test')
      .set('Authorization', `Bearer ${tokenBadJson}`)
      .send({ title: 'Hello', body: 'test', push_token: 'tok' });
    expect(res.status).toBe(503);
    expect(JSON.stringify(res.body)).toContain('PUSH_NOT_CONFIGURED');
  });

  it('JSON missing required fields keeps the app unconfigured (503 PUSH_NOT_CONFIGURED)', async () => {
    const res = await http(tMissingFields)
      .post('/api/v1/notifications/send-test')
      .set('Authorization', `Bearer ${tokenMissingFields}`)
      .send({ title: 'Hello', body: 'test', push_token: 'tok' });
    expect(res.status).toBe(503);
    expect(JSON.stringify(res.body)).toContain('PUSH_NOT_CONFIGURED');
  });
});
