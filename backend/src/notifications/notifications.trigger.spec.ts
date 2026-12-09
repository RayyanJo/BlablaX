/**
 * Production push trigger tests — a new message notifies recipients
 * automatically (Step 4 follow-up).
 *
 * HTTP via the real app; firebase-admin is mocked (same mocks as
 * notifications.spec.ts) — no live network. FCM_SERVICE_ACCOUNT_JSON
 * is set to a deliberately fake service-account shape so the provider
 * is "configured" and the mock `send` records every push. All tokens
 * below are fake test values.
 *
 * The trigger is fire-and-forget in MessagesService.send (it must
 * never delay or fail message delivery), so HTTP tests poll for the
 * mock push with `waitFor` instead of assuming it already happened.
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
  const sendMock = jest.fn(async () => 'mock-fcm-message-id');
  return { getMessaging: jest.fn(() => ({ send: sendMock })) };
});

// The mocked messaging client (same `send` fn the provider uses).
const mockSend = (getMessaging as unknown as jest.Mock)().send as jest.Mock;

import { ConfigService } from '@nestjs/config';
import { MessageType } from '../messages/dto';
import { closeTestApp, createTestApp, http, registerUser, TestApp } from '../test-utils';
import { InMemoryMediaRepository, InMemoryPushDeviceRepository } from '../database/in-memory-repositories';
import { MEDIA_REPOSITORY } from '../database/repositories';
import { MediaService } from '../media/media.service';
import { isInQuietHours, NotificationsService } from './notifications.service';

// Deliberately fake service-account shape (never real credentials).
const FAKE_SA_JSON = JSON.stringify({
  project_id: 'fake-project',
  private_key: '-----BEGIN PRIVATE KEY-----\nfake\n-----END PRIVATE KEY-----\n',
  client_email: 'fake@fake-project.iam.gserviceaccount.com',
});

const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));

async function waitFor(fn: () => boolean, timeoutMs = 5000): Promise<void> {
  const start = Date.now();
  for (;;) {
    if (fn()) return;
    if (Date.now() - start > timeoutMs) throw new Error('timed out waiting for condition');
    await sleep(50);
  }
}

describe('Push trigger — new message notifies recipients (FCM mocked)', () => {
  let t: TestApp;
  let a: { userId: string; token: string };
  let b: { userId: string; token: string };
  let convId: string;

  beforeAll(async () => {
    process.env.FCM_SERVICE_ACCOUNT_JSON = FAKE_SA_JSON;
    t = await createTestApp();
    a = await registerUser(t, 'trig-a@blablax.test', 'Alice');
    b = await registerUser(t, 'trig-b@blablax.test', 'Bob');
    const conv = await http(t)
      .post('/api/v1/conversations')
      .set('Authorization', `Bearer ${a.token}`)
      .send({ type: 'dm', participantIds: [a.userId, b.userId] });
    expect(conv.status).toBe(201);
    convId = conv.body.id;
    // Both users have a device — the sender must never be notified.
    await http(t)
      .post('/api/v1/notifications/devices')
      .set('Authorization', `Bearer ${b.token}`)
      .send({ device_id: 'bob-phone', platform: 'android', push_token: 'bob-fcm-token', provider: 'fcm' });
    await http(t)
      .post('/api/v1/notifications/devices')
      .set('Authorization', `Bearer ${a.token}`)
      .send({ device_id: 'alice-phone', platform: 'android', push_token: 'alice-fcm-token', provider: 'fcm' });
  });

  afterAll(async () => {
    await closeTestApp(t);
    delete process.env.FCM_SERVICE_ACCOUNT_JSON;
  });

  beforeEach(() => mockSend.mockClear());

  it('sends a push to the recipient (not the sender) with sender name + preview', async () => {
    const res = await http(t)
      .post(`/api/v1/conversations/${convId}/messages`)
      .set('Authorization', `Bearer ${a.token}`)
      .send({ type: 'text', content: 'Hello Bob, this is a test message' });
    expect(res.status).toBe(201);
    await waitFor(() => mockSend.mock.calls.length === 1);
    const sent = mockSend.mock.calls[0][0] as Record<string, unknown>;
    expect(sent.token).toBe('bob-fcm-token');
    expect(sent.notification).toEqual({ title: 'Alice', body: 'Hello Bob, this is a test message' });
    expect(sent.data).toMatchObject({ conversationId: convId, type: 'message' });
    expect(typeof (sent.data as Record<string, unknown>).messageId).toBe('string');
    // The in-app notification was recorded for Bob too.
    const list = await http(t).get('/api/v1/notifications').set('Authorization', `Bearer ${b.token}`);
    expect(list.body.data.some((n: { title: string; body: string }) => n.title === 'Alice' && n.body === 'Hello Bob, this is a test message')).toBe(true);
  });

  it('truncates long previews to 120 chars', async () => {
    const long = 'x'.repeat(200);
    await http(t)
      .post(`/api/v1/conversations/${convId}/messages`)
      .set('Authorization', `Bearer ${a.token}`)
      .send({ type: 'text', content: long });
    await waitFor(() => mockSend.mock.calls.length === 1);
    const sent = mockSend.mock.calls[0][0] as Record<string, unknown>;
    expect((sent.notification as { body: string }).body).toBe(`${'x'.repeat(120)}…`);
  });

  it('uses a label (not content) for media messages', async () => {
    // Reliability item 7: a media message needs a ready asset the sender owns.
    const mediaRepo = t.app.get(MEDIA_REPOSITORY) as InMemoryMediaRepository;
    const media = t.app.get(MediaService);
    const asset = await mediaRepo.create({ s3Key: `${a.userId}/photo.png`, ownerId: a.userId, mimeType: 'image/png', fileName: 'photo.png', fileSizeBytes: 10, mediaType: 'image' });
    await media.completeUpload(asset.id, a.userId);
    const res = await http(t)
      .post(`/api/v1/conversations/${convId}/messages`)
      .set('Authorization', `Bearer ${a.token}`)
      .send({ type: 'image', mediaId: asset.id });
    expect(res.status).toBe(201);
    await waitFor(() => mockSend.mock.calls.length === 1);
    const sent = mockSend.mock.calls[0][0] as Record<string, unknown>;
    expect((sent.notification as { body: string }).body).toBe('Sent a photo');
  });

  it('rejects a media message without mediaId (no push sent)', async () => {
    const res = await http(t)
      .post(`/api/v1/conversations/${convId}/messages`)
      .set('Authorization', `Bearer ${a.token}`)
      .send({ type: 'image' });
    expect(res.status).toBe(400);
    await sleep(300);
    expect(mockSend.mock.calls.length).toBe(0);
  });

  it('uses a label (not content) for dolphin messages', async () => {
    const res = await http(t)
      .post(`/api/v1/conversations/${convId}/messages`)
      .set('Authorization', `Bearer ${a.token}`)
      .send({ type: 'dolphin' });
    expect(res.status).toBe(201);
    expect(res.body.type).toBe('dolphin');
    await waitFor(() => mockSend.mock.calls.length === 1);
    const sent = mockSend.mock.calls[0][0] as Record<string, unknown>;
    expect((sent.notification as { body: string }).body).toBe('Sent a dolphin');
  });

  it('a failing push never breaks message delivery', async () => {
    mockSend.mockRejectedValueOnce(
      Object.assign(new Error('provider down'), { code: 'messaging/internal-error' }),
    );
    const res = await http(t)
      .post(`/api/v1/conversations/${convId}/messages`)
      .set('Authorization', `Bearer ${a.token}`)
      .send({ type: 'text', content: 'still delivered despite push outage' });
    expect(res.status).toBe(201);
    const list = await http(t)
      .get(`/api/v1/conversations/${convId}/messages`)
      .set('Authorization', `Bearer ${a.token}`);
    expect(list.body.some((m: { content?: string }) => m.content === 'still delivered despite push outage')).toBe(true);
  });

  it('messages toggle off suppresses the push (in-app record still created)', async () => {
    await http(t)
      .patch('/api/v1/notifications/preferences')
      .set('Authorization', `Bearer ${b.token}`)
      .send({ messages: false });
    await http(t)
      .post(`/api/v1/conversations/${convId}/messages`)
      .set('Authorization', `Bearer ${a.token}`)
      .send({ type: 'text', content: 'muted message' });
    await sleep(600);
    expect(mockSend).not.toHaveBeenCalled();
    await http(t)
      .patch('/api/v1/notifications/preferences')
      .set('Authorization', `Bearer ${b.token}`)
      .send({ messages: true });
  });

  it('quiet hours suppress the push', async () => {
    // Window covering "now" (±1h in UTC); the overnight-wrap logic
    // handles it even if it crosses midnight.
    const now = Date.now();
    const fmt = (d: Date) => `${String(d.getUTCHours()).padStart(2, '0')}:${String(d.getUTCMinutes()).padStart(2, '0')}`;
    await http(t)
      .patch('/api/v1/notifications/preferences')
      .set('Authorization', `Bearer ${b.token}`)
      .send({ quiet_hours: { enabled: true, start: fmt(new Date(now - 3_600_000)), end: fmt(new Date(now + 3_600_000)), timezone: 'UTC' } });
    await http(t)
      .post(`/api/v1/conversations/${convId}/messages`)
      .set('Authorization', `Bearer ${a.token}`)
      .send({ type: 'text', content: 'quiet message' });
    await sleep(600);
    expect(mockSend).not.toHaveBeenCalled();
    await http(t)
      .patch('/api/v1/notifications/preferences')
      .set('Authorization', `Bearer ${b.token}`)
      .send({ quiet_hours: { enabled: false } });
  });
});

describe('Push trigger — service level (E2EE, sender exclusion, corrupt token)', () => {
  let svc: NotificationsService;
  let repo: InMemoryPushDeviceRepository;

  beforeAll(() => {
    const config = {
      get: (key: string) =>
        key === 'push.fcmServiceAccountJson'
          ? FAKE_SA_JSON
          : key === 'jwt.refreshSecret'
            ? 'test-refresh-secret-for-push-tests'
            : undefined,
    } as unknown as ConfigService;
    repo = new InMemoryPushDeviceRepository();
    svc = new NotificationsService(config, repo);
  });

  beforeEach(() => mockSend.mockClear());

  it('E2EE messages use the generic body — never plaintext', async () => {
    await svc.registerDevice('recip-1', 'dev-e2ee', 'android', 'fcm', 'recip-fcm-token');
    const res = await svc.notifyNewMessage({
      conversationId: 'conv-e2ee',
      messageId: 'msg-e2ee',
      senderId: 'sender-1',
      senderDisplayName: 'Alice',
      recipients: ['recip-1'],
      isE2ee: true,
      type: MessageType.TEXT,
      content: 'top-secret-plaintext',
    });
    expect(res.sent).toBe(1);
    expect(mockSend).toHaveBeenCalledTimes(1);
    const sent = mockSend.mock.calls[0][0] as Record<string, unknown>;
    expect(sent.notification).toEqual({ title: 'Alice', body: 'New message' });
    expect(JSON.stringify(mockSend.mock.calls)).not.toContain('top-secret-plaintext');
  });

  it('never notifies the sender, even when the sender has devices', async () => {
    await svc.registerDevice('sender-2', 'dev-sender', 'android', 'fcm', 'sender-fcm-token');
    await svc.registerDevice('recip-2', 'dev-recip', 'android', 'fcm', 'recip-fcm-token-2');
    const res = await svc.notifyNewMessage({
      conversationId: 'conv-s',
      messageId: 'msg-s',
      senderId: 'sender-2',
      senderDisplayName: 'Alice',
      recipients: ['sender-2', 'recip-2'],
      isE2ee: false,
      type: MessageType.TEXT,
      content: 'hi',
    });
    expect(res.sent).toBe(1);
    const sent = mockSend.mock.calls[0][0] as Record<string, unknown>;
    expect(sent.token).toBe('recip-fcm-token-2');
  });

  it('an undecryptable stored token is skipped, never thrown', async () => {
    await svc.registerDevice('recip-3', 'dev-corrupt', 'android', 'fcm', 'recip-fcm-token-3');
    const [stored] = await repo.listByUser('recip-3');
    await repo.upsert({ ...stored, tokenCiphertext: 'garbage-not-a-ciphertext' });
    const res = await svc.notifyNewMessage({
      conversationId: 'conv-c',
      messageId: 'msg-c',
      senderId: 'sender-3',
      senderDisplayName: 'Alice',
      recipients: ['recip-3'],
      isE2ee: false,
      type: MessageType.TEXT,
      content: 'hi',
    });
    expect(res).toEqual({ recipients: 1, sent: 0 });
    expect(mockSend).not.toHaveBeenCalled();
  });
});

describe('isInQuietHours', () => {
  const base = {
    messages: true,
    calls: true,
    mentions: true,
    groups: true,
    channels: true,
    marketing: false,
    quiet_hours: { enabled: true, start: '22:00', end: '08:00', timezone: 'UTC' },
  };
  it('is quiet inside an overnight window, loud outside it', () => {
    expect(isInQuietHours(base, new Date('2026-12-03T23:30:00Z'))).toBe(true);
    expect(isInQuietHours(base, new Date('2026-12-03T07:59:00Z'))).toBe(true);
    expect(isInQuietHours(base, new Date('2026-12-03T12:00:00Z'))).toBe(false);
    expect(isInQuietHours(base, new Date('2026-12-03T08:00:00Z'))).toBe(false);
  });
  it('handles a daytime window', () => {
    const day = { ...base, quiet_hours: { enabled: true, start: '13:00', end: '14:00', timezone: 'UTC' } };
    expect(isInQuietHours(day, new Date('2026-12-03T13:30:00Z'))).toBe(true);
    expect(isInQuietHours(day, new Date('2026-12-03T15:00:00Z'))).toBe(false);
  });
  it('disabled quiet hours never suppress, and bad values fail open', () => {
    expect(isInQuietHours({ ...base, quiet_hours: { ...base.quiet_hours, enabled: false } }, new Date('2026-12-03T23:30:00Z'))).toBe(false);
    expect(isInQuietHours({ ...base, quiet_hours: { enabled: true, start: 'bogus', end: '08:00', timezone: 'UTC' } }, new Date('2026-12-03T23:30:00Z'))).toBe(false);
    expect(isInQuietHours({ ...base, quiet_hours: { enabled: true, start: '22:00', end: '08:00', timezone: 'Not/AZone' } }, new Date('2026-12-03T23:30:00Z'))).toBe(true);
  });
});
